module Harness
  # Lightweight class-level DSL for defining workflows. A workflow is a
  # sequence of named steps, each of which resolves a prompt and calls
  # Harness::Chat.
  #
  # In MVP, steps run sequentially. Each step records its predecessor's
  # id in the run_step row, so a DAG scheduler can drop in as phase 2
  # without changing the schema.
  class Workflow
    Step = Struct.new(:name, :uses, :model, :with, :tools, :predecessors, keyword_init: true) do
      def input_for(context)
        if with.respond_to?(:call)
          with.call(context)
        elsif with.is_a?(Hash)
          with
        else
          {}
        end
      end
    end

    class << self
      def registry
        @registry ||= {}
      end

      def define(slug, &block)
        builder = new(slug)
        builder.instance_eval(&block)
        registry[slug.to_sym] = builder
      end

      def find(slug)
        registry[slug.to_sym] || raise(WorkflowNotFound, slug)
      end

      def known
        registry.keys
      end

      def reset!
        @registry = nil
      end

      # Class-level convenience for symmetry with .find/.define.
      def run(slug, input: {}, context: {})
        find(slug).run(input: input, context: context)
      end
    end

    attr_reader :slug, :steps

    def initialize(slug)
      @slug = slug.to_sym
      @steps = []
    end

    def step(name, uses:, model: nil, with: {}, tools: [], predecessors: nil)
      # Default predecessors = all earlier step names in declared order.
      preds = predecessors || @steps.map(&:name)
      @steps << Step.new(
        name: name.to_sym,
        uses: uses.to_s,
        model: model,
        with: with,
        tools: Array(tools),
        predecessors: Array(preds).map(&:to_sym)
      )
    end

    # Convenience: create a Runner and call it. Saves one level of
    # indentation at the call site.
    def run(input: {}, context: {})
      Runner.new(self, input: input, context: context).run
    end
  end
end
