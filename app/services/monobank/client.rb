module Monobank
  class Client
    BASE_URL = 'https://api.monobank.ua/api/merchant'.freeze
    CURRENCY_UAH = 980
    INVOICE_VALIDITY = 24.hours
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 10

    # amount in kopecks. Returns { 'invoiceId' =>, 'pageUrl' => }.
    def create_invoice(amount:, reference:, destination:, redirect_url:, webhook_url:)
      request(:post, 'invoice/create', {
                amount: amount,
                ccy: CURRENCY_UAH,
                merchantPaymInfo: { reference: reference, destination: destination },
                redirectUrl: redirect_url,
                webHookUrl: webhook_url,
                validity: INVOICE_VALIDITY.to_i,
                paymentType: 'debit'
              }, required: %w[invoiceId pageUrl])
    end

    def invoice_status(invoice_id)
      request(:get, "invoice/status?#{{ invoiceId: invoice_id }.to_query}")
    end

    # Withdraws an invoice nobody has paid yet.
    def remove_invoice(invoice_id)
      request(:post, 'invoice/remove', { invoiceId: invoice_id })
    end

    def public_key
      request(:get, 'pubkey', required: %w[key])['key']
    end

    private

    def request(method, path, payload = nil, required: [])
      raise Error, 'monobank token is not configured' unless Monobank.enabled?

      response = RestClient::Request.execute(
        method: method, url: "#{BASE_URL}/#{path}", payload: payload&.to_json, headers: headers,
        open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT
      )
      parse(response.body, required)
    rescue RestClient::Exception, SystemCallError, SocketError, OpenSSL::SSL::SSLError, JSON::ParserError => e
      raise Error, "#{method} #{path.split('?').first}: #{e.message} #{e.try(:http_body)}".strip.truncate(300)
    end

    def parse(body, required)
      data = body.present? ? JSON.parse(body) : {}
      raise Error, 'unexpected answer' unless data.is_a?(Hash) && required.all? { |key| data[key].present? }

      data
    end

    def headers
      { 'X-Token' => Monobank.token, content_type: :json, accept: :json }
    end
  end
end
