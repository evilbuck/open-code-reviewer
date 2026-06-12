require "test_helper"

module Harness
  class ChatTest < ActiveSupport::TestCase
    class FakeResponse
      attr_reader :content, :input_tokens, :output_tokens

      def initialize(content:, input_tokens: 0, output_tokens: 0)
        @content = content
        @input_tokens = input_tokens
        @output_tokens = output_tokens
      end
    end

    class FakeChat
      def initialize(behavior)
        @behavior = behavior
      end

      def with_instructions(_)
        self
      end

      def ask(_input)
        case @behavior
        when :ok
          FakeResponse.new(content: "hello world", input_tokens: 100, output_tokens: 50)
        when :boom
          raise StandardError, "boom"
        end
      end
    end

    setup do
      @original_chat = ::RubyLLM.method(:chat)
    end

    teardown do
      ::RubyLLM.define_singleton_method(:chat, @original_chat)
    end

    test "records latency and cost for a successful chat" do
      ::RubyLLM.define_singleton_method(:chat) { |**| FakeChat.new(:ok) }

      chat = Harness::Chat.new(
        model: "openai/gpt-5.2",
        prompt_body: "You are a test.",
        input: "ping"
      )
      response = chat.call
      assert response.ok?
      assert_equal "hello world", response.output
      assert_equal 100, response.usage[:prompt_tokens]
      assert_equal 50, response.usage[:completion_tokens]
      assert response.usage[:cost_usd].present?
    end

    test "captures errors gracefully" do
      ::RubyLLM.define_singleton_method(:chat) { |**| FakeChat.new(:boom) }

      chat = Harness::Chat.new(model: "openai/gpt-5.2", prompt_body: "x", input: "y")
      response = chat.call
      refute response.ok?
      assert_equal "boom", response.error.message
    end
  end
end
