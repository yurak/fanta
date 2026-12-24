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
