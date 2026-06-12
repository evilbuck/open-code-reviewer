module Harness
  class ApplicationRecord < ActiveRecord::Base
    self.abstract_class = true

    connects_to(database: { writing: :primary, reading: :primary }) if respond_to?(:connects_to)
  end
end
