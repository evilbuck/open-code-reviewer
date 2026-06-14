require "test_helper"

module Harness
  class PricerTest < ActiveSupport::TestCase
    test "computes USD cost for a known model" do
      # 1M input + 1M output on gpt-5.2: 5.00 + 15.00 = 20.00
      cost = Harness::Pricer.cost_usd(model: "openai/gpt-5.2", prompt_tokens: 1_000_000, completion_tokens: 1_000_000)
      assert_in_delta 20.0, cost, 0.001
    end

    test "returns 0 for zero tokens" do
      cost = Harness::Pricer.cost_usd(model: "openai/gpt-5.2", prompt_tokens: 0, completion_tokens: 0)
      assert_in_delta 0.0, cost, 0.001
    end

    test "scales with token count" do
      cost = Harness::Pricer.cost_usd(model: "openai/gpt-5.2", prompt_tokens: 500_000, completion_tokens: 0)
      assert_in_delta 2.5, cost, 0.001
    end

    test "raises UnknownModel for an unlisted model" do
      assert_raises(Harness::Pricer::UnknownModel) do
        Harness::Pricer.cost_usd(model: "unknown/model", prompt_tokens: 100, completion_tokens: 100)
      end
    end

    test "rates_for returns the right row" do
      rates = Harness::Pricer.rates_for("xai/grok-3")
      assert_equal 3.0, rates[:prompt]
      assert_equal 15.0, rates[:completion]
    end

    test "rates_for returns the right row for :minimax provider" do
      # Pricing key is the workflow `model:` string verbatim. The
      # :minimax (Anthropic-compat) provider is the registered provider
      # for MiniMax, so the key must use the `minimax/` prefix to match.
      rates = Harness::Pricer.rates_for("minimax/MiniMax-M3")
      assert_equal 1.0, rates[:prompt]
      assert_equal 4.0, rates[:completion]
    end

  end
end
