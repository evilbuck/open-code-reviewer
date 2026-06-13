require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  # Phase 1: this test exists to prove the controller is autoloadable.
  # The route DELETE /auth/github is added in Phase 5, which expands this file
  # with the full round-trip test (auth → connect → destroy).

  test "SessionsController is autoloadable and the destroy action is defined" do
    assert defined?(SessionsController),
      "SessionsController constant must resolve under Zeitwerk autoload"
    assert_includes SessionsController.action_methods.to_a, "destroy",
      "SessionsController must define a #destroy action"
  end
end
