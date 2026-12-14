function [passed,failureClass] = v003_repaired_case_status(cfg,result)
%V003_REPAIRED_CASE_STATUS Apply the case checks to computed or saved metrics.
currentPass = result.current_balance_pass;
taskPass = ~cfg.taskMetricsEnable || result.task_hard_constraints_pass;
isW2 = startsWith(string(cfg.id),"W2_");
isW3 = startsWith(string(cfg.id),"W3_");
isW4 = startsWith(string(cfg.id),"W4_");
isW5 = startsWith(string(cfg.id),"W5_");
isW6 = startsWith(string(cfg.id),"W6_");
% Both W11 runs use the full task checks, regardless of the preview setting.
isTaskCase = cfg.taskMetricsEnable || startsWith(string(cfg.id),"R0_");
passed = result.ac_truth_pass && ...
    (~isW2 || result.startup_current_pass) && ...
    (~isW3 || (result.startup_current_pass && currentPass)) && ...
    (~isW4 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass)) && ...
    (~isW5 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass)) && ...
    (~isW6 || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass && ...
    result.dab_control_pass)) && ...
    (~isTaskCase || (result.startup_current_pass && currentPass && ...
    result.power_ledger_pass && result.mmc_energy_stability_pass && ...
    result.dab_control_pass && taskPass));
if passed
    failureClass = "none";
elseif ~result.ac_truth_pass
    failureClass = "AC truth assertion";
elseif isW3 && ~currentPass
    failureClass = "three-phase current balance assertion";
elseif isW4 && ~result.power_ledger_pass
    failureClass = "physical power ledger assertion";
elseif isW5 && ~result.mmc_energy_stability_pass
    failureClass = "MMC hierarchical energy assertion";
elseif isW6 && ~result.dab_control_pass
    failureClass = string(result.dab_failure_class);
elseif isTaskCase && ~result.startup_current_pass
    failureClass = "startup raw arm current above 1.2 kA";
elseif isTaskCase && ~currentPass
    failureClass = "three-phase current balance assertion";
elseif isTaskCase && ~result.task_hard_constraints_pass
    failureClass = string(result.task_failure_class);
elseif isTaskCase && ~result.power_ledger_pass
    failureClass = "physical power ledger assertion";
elseif isTaskCase && ~result.mmc_energy_stability_pass
    failureClass = "MMC hierarchical energy assertion";
elseif isTaskCase && ~result.dab_control_pass
    failureClass = string(result.dab_failure_class);
else
    failureClass = "startup raw arm current above 1.2 kA";
end
end
