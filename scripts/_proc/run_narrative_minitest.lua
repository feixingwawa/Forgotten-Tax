local tests = {
    "core.tests.test_ch02_runner",
    "core.tests.test_evidence_integration",
    "core.tests.test_save_migration",
    "core.tests.test_yaml_loader",
    "core.tests.test_contract_loader",
    "core.tests.test_state_store",
    "core.tests.test_event_bus",
    "core.tests.test_condition_evaluator",
    "core.tests.test_result_committer",
}
function Start()
    local ok, err = pcall(function()
        for _, name in ipairs(tests) do require(name) end
        require("core.tests.minitest_p1").finish()
    end)
    if not ok then print("[minitest] FAILED: " .. tostring(err)) end
    engine:Exit()
end
