module JoinPayments
  # Webhooks get lost, and none is sent when an invoice expires. The frequent run asks about open
  # invoices and about paid ones whose refund is awaited. The daily one (refunds: true) goes through
  # all recent payments, for a refund nobody here was waiting for.
  class Syncer < ApplicationService
    REFUND_WINDOW = 6.months

    attr_reader :refunds

    def initialize(refunds: false)
      @refunds = refunds
    end

    def call
      return { checked: 0, failed: 0 } unless Monobank.enabled?

      payments = (refunds ? recent_successes : pressing).to_a

      { checked: payments.size, failed: payments.count { |payment| !refresh(payment) } }
    end

    private

    def pressing
      JoinPayment.unsettled.or(JoinPayment.success.where(join_charge: JoinCharge.refund_due.select(:id)))
    end

    def recent_successes
      JoinPayment.success.where(created_at: REFUND_WINDOW.ago..)
    end

    def refresh(payment)
      Refresher.call(payment)
      true
    rescue Monobank::Error => e
      Rails.logger.warn("[monobank] sync invoice=#{payment.invoice_id}: #{e.message}")
      false
    end
  end
end
