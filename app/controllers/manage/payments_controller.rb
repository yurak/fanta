module Manage
  class PaymentsController < Manage::BaseController
    def index
      @query = JoinCharges::Query.new(params)
      @charges = @query.charges.page(params[:page]).per(PER_PAGE)
    end
  end
end
