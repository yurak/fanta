class JoinPaymentsController < ApplicationController
  def create
    join = current_user.joins.find_by(id: params.expect(:join_id))
    return redirect_to joins_path unless join&.charge

    page = JoinPayments::InvoiceOpener.call(join.charge, redirect_url: join_url(join, returned: 1),
                                                         webhook_url: api_monobank_webhooks_url)
    return redirect_to page, allow_other_host: true if page

    # Paid meanwhile, or the bank is still busy with the previous attempt: the page says which.
    redirect_to join_path(join)
  rescue Monobank::Error => e
    Rails.logger.error("[monobank] open join=#{join.id}: #{e.message}")
    redirect_to join_path(join), alert: t('join.payment.bank_unavailable')
  end
end
