module JoinPayments
  # Returns the bank page where the charge can be paid, or nil when it must not be paid now. The
  # charge stays locked while the bank answers, so a double click gets the same invoice twice.
  # Raises Monobank::Error when the bank does not answer.
  class InvoiceOpener < ApplicationService
    # An invoice about to expire is replaced, or the manager would lose it while typing the card.
    EXPIRY_MARGIN = 10.minutes

    attr_reader :charge, :redirect_url, :webhook_url

    def initialize(charge, redirect_url:, webhook_url:)
      @charge = charge
      @redirect_url = redirect_url
      @webhook_url = webhook_url
    end

    def call
      result = charge.with_lock { page_url_or_error }
      raise result if result.is_a?(Monobank::Error)

      result
    end

    private

    # The error leaves the transaction as a value: raised inside, it would roll back what has just been
    # learnt from the bank about the previous invoice.
    def page_url_or_error
      (reusable_invoice || replace_invoice)&.page_url if charge.payable?
    rescue Monobank::Error => e
      e
    end

    def reusable_invoice
      charge.payments.created.where('expires_at > ?', EXPIRY_MARGIN.from_now).order(:id).last
    end

    def replace_invoice
      withdrawn = InvoiceCanceller.call(charge)
      # Cancelling may have learnt that the old invoice was paid after all, or is being paid.
      return if charge.reload.paid? || charge.checking?
      raise Monobank::Error, "cannot withdraw the previous invoice of charge=#{charge.id}" unless withdrawn

      create_invoice
    end

    def create_invoice
      invoice = Monobank::Client.new.create_invoice(
        amount: charge.amount, reference: "join-#{charge.join_id}-#{charge.payments.count + 1}", destination: destination,
        redirect_url: redirect_url, webhook_url: webhook_url
      )

      charge.payments.create!(invoice_id: invoice['invoiceId'], page_url: invoice['pageUrl'],
                              amount: charge.amount, expires_at: Monobank::Client::INVOICE_VALIDITY.from_now)
    end

    def destination
      I18n.t('join.payment.destination', tournament: charge.join.tournament.name)
    end
  end
end
