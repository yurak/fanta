class WelcomeController < ApplicationController
  skip_before_action :authenticate_user!

  respond_to :html

  def index
    return unless current_user

    # Managers land on their own board rather than the list of divisions: it is the one page that
    # answers "what needs me, in which league" without picking a league first. Somebody with no
    # active league has no board to show — 1817 of 3193 accounts hold no team at all and another
    # 821 only archived ones — so they go to the join list instead, which is the one thing left
    # for them to do.
    redirect_to current_user.active_leagues? ? dashboard_path : joins_path
  end

  # Price in hryvnias => its tournaments, the dearest first.
  def fees
    @fees = Tournament.where.not(subscription_price: nil).order(subscription_price: :desc, id: :asc).group_by(&:subscription_price)
  end
end
