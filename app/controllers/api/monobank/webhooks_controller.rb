module Api
  module Monobank
    # Anything but a 200 makes the bank repeat the call, up to three times.
    class WebhooksController < Api::ApplicationController
      skip_before_action :authenticate_user!
      skip_forgery_protection

      def create
        body = request.raw_post
        return head(:forbidden) unless ::Monobank::WebhookVerifier.call(body, request.headers['X-Sign'])

        data = JSON.parse(body)
        payment = JoinPayment.find_by(invoice_id: data['invoiceId'].to_s)
        # Also the case when the webhook outruns the transaction that stores the invoice.
        return head(:not_found) unless payment

        JoinPayments::StatusUpdater.call(payment, data)
        head :ok
      rescue JSON::ParserError
        head :bad_request
      end
    end
  end
end
