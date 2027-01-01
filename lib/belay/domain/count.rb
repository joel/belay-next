# frozen_string_literal: true

module Belay
  module Domain
    # A number that may never fall across an update, such as the number of rows in a table.
    Count = Data.define(:service, :command, :what)
  end
end
