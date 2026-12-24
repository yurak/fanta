module JoinPayments
  # The only place where the bank settles a charge. `data` is the body of a webhook or the answer of
  # invoice/status, which are the same document. Both arrive repeatedly and in any order.
  class StatusUpdater < ApplicationService
    attr_reader :payment, :charge, :status, :modified_at, :failure_reason

    def initialize(payment, data)
      @payment = payment
      @charge = payment.join_charge
      @status = effective_status(data)
      @modified_at = data['modifiedDate'].presence && Time.zone.parse(data['modifiedDate'])
      @failure_reason = data['failureReason']
    end

    def call
      charge.with_lock do
        payment.reload
        next unless applicable?

        payment.update!(status: status, bank_modified_at: modified_at || payment.bank_modified_at,
                        failure_reason: failure_reason)
        settle
      end
    end

    private

    # finalAmount is what is left after refunds. A full refund may keep the status 'success'.
    def effective_status(data)
      data['status'] == 'success' && data['finalAmount']&.zero? ? 'reversed' : data['status']
    end

    def applicable?
      unless JoinPayment.statuses.key?(status)
        Rails.logger.error("[monobank] invoice=#{payment.invoice_id} unknown status=#{status.inspect}")
        return false
      end
      return false if payment.status == status || payment.reversed?
      # Dates have a precision of a second, so the order inside one comes from the status itself.
      return status == 'reversed' if payment.success?

      !outdated?
    end

    def outdated?
      modified_at.present? && payment.bank_modified_at.present? && modified_at < payment.bank_modified_at
    end

    def settle
      charge.payments.reset
      if payment.success?
        confirm unless charge.paid?
      elsif payment.reversed? && charge.received_count.zero?
        charge.refunded!
      end
    end

    def confirm
      charge.update!(status: :paid, paid_at: Time.current)
      # A rejected manager is owed a refund, "payment received" would only confuse them.
      Notifications::Creator.call(notifiable: payment, kind: :join_paid, priority: :high) unless charge.join.rejected?
    end
  end
end
