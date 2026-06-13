ENV["RAILS_ENV"] ||= "test"
require_relative "../../../config/environment"
require "rails/test_help"
require "minitest/autorun"

module ActiveSupport
  class TestCase
    parallelize(workers: 1)
    self.use_transactional_tests = true
  end
end
