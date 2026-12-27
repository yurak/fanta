module JoinPaymentsHelper
  # 30000 -> "300 ₴", 27750 -> "277.50 ₴"
  def hryvnias(kopecks)
    whole, rest = kopecks.divmod(JoinCharge::KOPECKS)
    "#{whole}#{format('.%02d', rest) if rest.positive?} ₴"
  end

  # What a person has to know about the money of an application, most pressing first.
  def charge_state(charge)
    return :refund_due if charge.refund_due?
    return :free if charge.free?
    return :checking if charge.checking?

    charge.status.to_sym
  end

  def history_amount(charge)
    received = charge.received_amount
    hryvnias(received.positive? ? received : charge.amount)
  end

  def manager_charge_state(charge)
    state = charge_state(charge)
    state == :refund_due ? t('join.payment.history.refund_due') : t("join.payment.state.#{state}")
  end

  def payment_badge(charge)
    tag.span(manager_charge_state(charge), class: "join-payment-badge join-payment-#{charge_state(charge)}")
  end

  def last_payment_declined?(charge)
    charge.payable? && charge.last_payment&.failure?
  end

  # The first two steps are about arranging the payment with an admin.
  def join_steps(charge)
    steps = t('join.submitted_page.steps')
    return steps unless charge
    return steps.drop(2) if charge.paid?

    [t('join.payment.step')] + steps.drop(2)
  end

  # Applications whose payment the admin follows on the site rather than in a chat.
  def payment_tracked?(join)
    join.tournament.mantra? && (Monobank.enabled? || join.charge.present?)
  end
end
