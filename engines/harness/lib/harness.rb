require "harness/version"
require "harness/engine"

# Top-level namespace for the harness. Everything in the engine lives under
# this module so the future gem extraction is a path copy, not a refactor.
module Harness
  class Error < StandardError; end
  class PromptNotFound < Error
    attr_reader :slug

    def initialize(slug)
      @slug = slug
      super("prompt not found: #{slug.inspect}")
    end
  end
  class WorkflowNotFound < Error
    attr_reader :slug

    def initialize(slug)
      @slug = slug
      super("workflow not found: #{slug.inspect}")
    end
  end
end

# Load all engine internals eagerly. Order matters: Config + Pricer have
# no dependencies, Prompt::Loader + Resolver + Workflow + Chat depend on
# the host app + db.
require "harness/config"
require "harness/pricer"
require "harness/prompt/loader"
require "harness/prompt/resolver"
require "harness/workflow"
require "harness/workflow/runner"
require "harness/chat"
