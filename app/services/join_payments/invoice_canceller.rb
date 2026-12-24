module JoinPayments
  # Withdraws the unpaid invoices of a charge, so that nobody can pay an amount that no longer holds.
  # A failed one is withdrawn too: the bank does not promise that its page is dead.
  # Returns false when one may still bring money: the bank is processing it or cannot be reached.
  class InvoiceCanceller < ApplicationService
    attr_reader :charge

    def initialize(charge)
      @charge = charge
    end

    def call
      charge.payments.unsettled.or(charge.payments.failure).order(:id).map { |payment| withdraw(payment) }.all?
    end

    private

    def withdraw(payment)
      Monobank::Client.new.remove_invoice(payment.invoice_id)
      payment.expired!
      true
    rescue Monobank::Error => e
      Rails.logger.warn("[monobank] remove invoice=#{payment.invoice_id}: #{e.message}")
      closed_by_bank?(payment)
    end

    def closed_by_bank?(payment)
      Refresher.call(payment)
      payment.failure? || payment.expired?
    rescue Monobank::Error => e
      Rails.logger.warn("[monobank] status invoice=#{payment.invoice_id}: #{e.message}")
      false
    end
  end
end
