module Joins
  # Sends an application for review. Saving the squad calls this every time, so only a join that is
  # not in review yet may move: an approved one must not fall back to pending, and one submitted
  # before online payment existed must not be charged for an edit (its manager may have paid already).
  class Submitter < ApplicationService
    attr_reader :join

    def initialize(join)
      @join = join
    end

    def call
      join.with_lock do
        next unless join.initial? || join.rejected?

        join.pending!
        JoinCharges::Creator.call(join)
      end
    end
  end
end
