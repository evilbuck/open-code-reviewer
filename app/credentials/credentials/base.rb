# frozen_string_literal: true

# Host-side credential adapters for the harness engine.
#
# These live OUTSIDE the engine on purpose:
#   - the harness engine is open source and ships a generic swappable hook
#     (Harness.config.credentials_provider)
#   - the actual key sources (Rails credentials today; a multi-tenant
#     encrypted DB later) are proprietary and owned by the host app.
#
# Contract (duck-typed; the engine never type-checks):
#   api_key(provider_id)  -> String | nil
#   api_base(provider_id) -> String | nil
#
# To add a new key source: subclass Credentials::Base and swap the instance
# in config/initializers/harness.rb.
module Credentials
  # Abstract contract. Subclasses implement #api_key and #api_base.
  # Raising NotImplementedError here documents the seam and makes
  # half-implemented adapters fail loudly in tests.
  class Base
    def api_key(_provider_id)
      raise NotImplementedError, "#{self.class} must implement #api_key"
    end

    def api_base(_provider_id)
      raise NotImplementedError, "#{self.class} must implement #api_base"
    end
  end
end
