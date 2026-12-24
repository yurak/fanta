module JoinPayments
  # Asks the bank about one invoice. Raises Monobank::Error when the bank does not answer.
  class Refresher < ApplicationService
    attr_reader :payment

    def initialize(payment)
      @payment = payment
    end

    def call
      StatusUpdater.call(payment, Monobank::Client.new.invoice_status(payment.invoice_id))
      payment.reload
    end
  end
end
