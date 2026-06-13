ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...

    # Wipe test data before each test so non-transactional test classes
    # (`use_transactional_tests = false`) don't accumulate rows that
    # later violate the foreign-key check at fixture load time.
    setup do
      if self.class.use_transactional_tests != true
        # Truncate in reverse-FK order so we don't violate constraints.
        Review.delete_all if defined?(Review) && Review.table_exists?
        Repository.delete_all if defined?(Repository) && Repository.table_exists?
        User.delete_all if defined?(User) && User.table_exists?
      end
    end
  end
end
