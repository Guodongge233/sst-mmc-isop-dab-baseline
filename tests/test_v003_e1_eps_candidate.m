classdef test_v003_e1_eps_candidate < matlab.unittest.TestCase
    %TEST_V003_E1_EPS_CANDIDATE Static and checkpoint-backed E1 tests.

    properties (SetAccess = private)
        RepoRoot
        Fixture
        Parameters
    end

    methods (TestClassSetup)
        function addRepositoryAndFixture(testCase)
            repoRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                repoRoot,IncludingSubfolders=true));
            testCase.RepoRoot = repoRoot;
            testCase.Fixture = readtable(fullfile(repoRoot,'tests', ...
                'fixtures','v003_dab_coupled_checkpoint_fixture.csv'), ...
                'TextType','string');
            testCase.Parameters = v003_dab_physical_parameters_from_model();
        end
    end

    methods (Test)
        function testSymmetricGateTruthAndZeroVoltSeconds(testCase)
            cycle = bridge_cycle(3,2);

            testCase.verifyEqual(cycle.primary( ...
                [1 2 24 25 26 27 49 50]),[0;1;1;0;0;-1;-1;0]);
            testCase.verifyEqual(sum(cycle.primary),0);
            testCase.verifyEqual(sum(cycle.secondary),0);
            testCase.verifyEqual(cycle.primary,cycle.legA-cycle.legB);
            testCase.verifyTrue(all(ismember(cycle.primary,[-1 0 1])));
        end

        function testDeltaZeroStrictlyDegeneratesToSps(testCase)
            cycle = bridge_cycle(3,0);
            slot = (0:49).';
            expectedPrimary = ones(50,1);
            expectedPrimary(slot >= 25) = -1.0;
            expectedSecondary = ones(50,1);
            expectedSecondary(mod(slot-3,50) >= 25) = -1.0;

            testCase.verifyEqual(cycle.primary,expectedPrimary);
            testCase.verifyEqual(cycle.secondary,expectedSecondary);
            testCase.verifyEqual(cycle.legA,double(expectedPrimary > 0));
            testCase.verifyEqual(cycle.legB,double(expectedPrimary < 0));
        end

        function testRuntimeStepMatchesApprovedCoupledModel(testCase)
            p = testCase.Parameters;
            matrices = v003_dab_coupled_matrices(p);
            x = [87.0;-63.0];
            [xOffline,segment] = v003_dab_coupled_segment( ...
                x,851.0,799.0,1,-1,p,matrices);
            [i1,i2,int1,int2] = v003_dab_eps_step_codegen( ...
                x(1),x(2),851.0,p.n_primary_secondary*799.0,1,-1);

            testCase.verifyEqual([i1;i2],xOffline,AbsTol=2.0e-12);
            testCase.verifyEqual([int1;int2],segment.integral_x_As, ...
                AbsTol=2.0e-15);
        end

        function testPhysicalParametersAndLimits(testCase)
            p = testCase.Parameters;
            row = fixture_latch(testCase.Fixture,"s6_module4_level3");
            primaryLimit = 1.20*sqrt(2.0)*140.0e3/833.0;
            secondaryLimit = 1.20*sqrt(2.0)*140.0e3/800.0;

            testCase.verifyEqual(p.primary_peak_screen_A, ...
                primaryLimit,AbsTol=1.0e-12);
            testCase.verifyEqual(p.secondary_peak_screen_A, ...
                secondaryLimit,AbsTol=1.0e-12);
            testCase.verifyEqual(p.L_external_H,2.5e-6,AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_primary_leakage_H,5.3e-6, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_secondary_leakage_H,5.0e-6, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(p.L_magnetizing_H,0.5e-3, ...
                AbsTol=1.0e-15);
            testCase.verifyEqual(row.IdcL_A-row.Isec_A/ ...
                p.n_primary_secondary,row.ImagDab_A,AbsTol=1.0e-6);
        end

        function testS6CheckpointCoupledPrediction(testCase)
            row = fixture_latch(testCase.Fixture,"s6_module4_level3");
            sps = predict_fixture(row,4,3,0,3,0);
            eps = predict_fixture(row,4,3,0,3,2);

            testCase.verifyEqual(sps.IpkPrimary_A, ...
                300.167260372,AbsTol=1.0e-9);
            testCase.verifyEqual(sps.IpkSecondary_A, ...
                292.911738946,AbsTol=1.0e-9);
            testCase.verifyEqual(eps.IpkPrimary_A, ...
                234.587341109,AbsTol=1.0e-9);
            testCase.verifyEqual(eps.IpkSecondary_A, ...
                227.101340946,AbsTol=1.0e-9);
            testCase.verifyEqual(eps.Pprimary_W, ...
                139807.852868769,AbsTol=1.0e-6);
            testCase.verifyGreaterThan( ...
                sps.IpkPrimary_A-eps.IpkPrimary_A,60.0);
        end

        function testPlanRefreshUsesAllRealtimeModuleStates(testCase)
            row = fixture_latch(testCase.Fixture,"s6_module4_level3");
            plan = checkpoint_plan(row);
            sps = predict_fixture(row,4,3,0,3,0);

            testCase.verifyEqual(plan.pPrimary(4),sps.Pprimary_W, ...
                AbsTol=1.0e-6);
            testCase.verifyEqual(plan.iPeakPrimary(4), ...
                sps.IpkPrimary_A,AbsTol=1.0e-9);
            testCase.verifyTrue(all(isfinite(plan.pPrimary)));
            testCase.verifyTrue(all(plan.iPeakPrimary > 0.0));
            testCase.verifyEqual(numel(plan.feasible),24);
        end

        function testS6SelectorRetainsPowerAndChoosesEps(testCase)
            selected = s6_selector(testCase.Fixture);

            testCase.verifyEqual(selected.phiLevel,3);
            testCase.verifyEqual(selected.deltaLevel,2);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyEqual(selected.IpkPrimary_A, ...
                234.587341109,AbsTol=1.0e-9);
            testCase.verifyEqual(selected.Pprimary_W, ...
                139807.852868769,AbsTol=1.0e-6);
            testCase.verifyLessThan(selected.currentViolation,1.0e-12);
        end

        function testS8RecoveryDoesNotLockAtZeroPhase(testCase)
            selected = s8_selector(testCase.Fixture,false);

            testCase.verifyEqual(selected.phiLevel,1);
            testCase.verifyEqual(selected.deltaLevel,0);
            testCase.verifyTrue(selected.feasible);
            testCase.verifyEqual(selected.Pprimary_W, ...
                63072.650,AbsTol=1.0);
            testCase.verifyNotEqual(selected.phiLevel,0);
        end

        function testOnlineSelectorSeparatesElectricalAndControlVoltage(testCase)
            s6 = s6_selector(testCase.Fixture,800.0);
            s8 = s8_selector(testCase.Fixture,false,800.0056);
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e1_eps.m'));

            testCase.verifyEqual(s6.IpkPrimary_A, ...
                234.587341109,AbsTol=1.0e-9);
            testCase.verifyEqual(s6.IpkSecondary_A, ...
                227.101340946,AbsTol=1.0e-9);
            testCase.verifyEqual(s8.IpkPrimary_A, ...
                279.327241807,AbsTol=1.0e-9);
            testCase.verifyEqual(s8.IpkSecondary_A, ...
                265.988266691,AbsTol=1.0e-9);
            testCase.verifyNotEqual(s8.vLvElectrical,s8.vLvControl);
            testCase.verifyTrue(contains(source, ...
                'vLvElectrical = vLvRaw;'));
            testCase.verifyTrue(contains(source, ...
                'pLoad = max(real(ILoad),0.0)*max(vLvControl,10.0);'));
            testCase.verifyTrue(contains(source, ...
                'iLv(updateModule),iSecLv(updateModule),vp,vLvElectrical'));
        end

        function testPredictionBiasUsesMatchingPowerChannels(testCase)
            pPrimary = 100.0e3*ones(1,24);
            pSecondary = 95.0e3*ones(1,24);
            [biasPrimary,biasSecondary,pPrimaryTotal,pSecondaryTotal] = ...
                v003_dab_eps_prediction_bias_codegen(2.42e6,2.30e6, ...
                pPrimary,pSecondary,2.8e6);
            legacyWrongSecondary = 2.30e6-pPrimaryTotal;
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e1_eps.m'));

            testCase.verifyEqual(pPrimaryTotal,2.40e6,AbsTol=1.0e-9);
            testCase.verifyEqual(pSecondaryTotal,2.28e6,AbsTol=1.0e-9);
            testCase.verifyEqual(biasPrimary,20.0e3,AbsTol=1.0e-9);
            testCase.verifyEqual(biasSecondary,20.0e3,AbsTol=1.0e-9);
            testCase.verifyEqual(legacyWrongSecondary,-100.0e3, ...
                AbsTol=1.0e-9);
            testCase.verifyTrue(contains(source, ...
                'pPredPrimaryActive,pPredSecondaryActive,PmaxTotal'));
            testCase.verifyTrue(contains(source, ...
                'pPredSecondaryNext(updateModule) = selectedSecondaryPower;'));
        end

        function testAllInfeasibleFallbackStillTransfersPower(testCase)
            selected = s8_selector(testCase.Fixture,true);

            testCase.verifyFalse(selected.feasible);
            testCase.verifyNotEqual(selected.phiLevel,0);
            testCase.verifyGreaterThan(selected.Pprimary_W,0.0);
            testCase.verifyGreaterThan(selected.currentViolation,0.0);
            testCase.verifyGreaterThan(selected.fallbackResidual, ...
                selected.currentViolation);
        end

        function testFeasibleFirstAndContinuousFallbackOrdering(testCase)
            feasibleWins = v003_dab_eps_candidate_better( ...
                1,10.0,0.8,1,0,0.1,0.2);
            lowerResidualWins = v003_dab_eps_candidate_better( ...
                0,5.0,0.3,1,0,1.0,0.4);
            higherResidualLoses = v003_dab_eps_candidate_better( ...
                0,0.1,0.5,1,0,10.0,0.4);

            testCase.verifyTrue(feasibleWins);
            testCase.verifyTrue(lowerResidualWins);
            testCase.verifyFalse(higherResidualLoses);
        end

        function testCarrierInterleaveAndHeldWaveformSemantics(testCase)
            gatesAtZero = gate_snapshot(0.0);
            gatesAtTwoUs = gate_snapshot(2.0e-6);
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_e1_eps.m'));

            testCase.verifyEqual(gatesAtZero.module2, ...
                gatesAtTwoUs.module1);
            testCase.verifyEqual(count(source, ...
                'deltaActive(j) = deltaNext(j);'),1);
            testCase.verifyTrue(contains(source, ...
                'if cycleNow > carrierCycleLast(j)'));
            testCase.verifyTrue(contains(source, ...
                'dab_eps_gates(t,fs,phiGate,deltaActive'));
        end

        function testProductionPhiSignMapping(testCase)
            positive = mapped_gate_snapshot(3);
            negative = mapped_gate_snapshot(-3);

            testCase.verifyEqual(positive.primary,[1 0]);
            testCase.verifyEqual(positive.secondary,[0 1]);
            testCase.verifyEqual(negative.primary,[1 0]);
            testCase.verifyEqual(negative.secondary,[1 0]);
        end

        function testGridAndCodegenSource(testCase)
            selector = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_select_codegen.m'));
            predictor = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_candidate_predict_codegen.m'));
            step = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'v003_dab_eps_step_codegen.m'));

            testCase.verifyTrue(contains(selector, ...
                'for deltaLevel = 0:2:24'));
            testCase.verifyTrue(contains(selector,'for phiLevel = -7:7'));
            testCase.verifyFalse(contains(selector,'80.0*'));
            testCase.verifyFalse(contains(predictor,'ode45('));
            testCase.verifyFalse(contains(step,'expm('));
            testCase.verifyTrue(contains(predictor,'%#codegen'));
            testCase.verifyTrue(contains(step,'%#codegen'));
        end

        function testIsecPortAndPhysicalDirection(testCase)
            evidence = e1_port_evidence();

            testCase.verifyEqual(evidence.controllerPort,21);
            testCase.verifyEqual(evidence.controllerSize,'[1 24]');
            testCase.verifyEqual(evidence.sourcePort,17);
            testCase.verifyEqual(evidence.referenceBlock, ...
                'spsCurrentMeasurementLib/Current Measurement');
            testCase.verifyTrue(evidence.leftIsTransformer);
            testCase.verifyTrue(evidence.rightIsBridge);
        end

        function testCaseIdentityAndProductionIsolation(testCase)
            e1 = v003_e1_eps_case();
            s6 = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            comparable = e1;
            comparable.id = s6.id;
            comparable.label = s6.label;
            comparable.candidateVariant = s6.candidateVariant;
            isolation = production_isolation(testCase.RepoRoot);

            testCase.verifyEqual(comparable,s6);
            testCase.verifyEqual(e1.candidateVariant,'e1_eps');
            testCase.verifyEqual(e1.C2_F,520e-6,AbsTol=eps);
            testCase.verifyTrue(isolation.gitClean);
            testCase.verifyTrue(isolation.first256DbgEqual);
            testCase.verifyEqual(isolation.productionDbgSize,256);
            testCase.verifyEqual(isolation.e1DbgSize,286);
            testCase.verifyTrue(isolation.primaryPowerDbgMapped);
            testCase.verifyTrue(isolation.secondaryPowerDbgMapped);
        end

        function testChartSourceSyncAndNoMvdc(testCase)
            info = sync_v003_ac2_minimal_readonly(v003_e1_eps_plant());

            testCase.verifyTrue(info.chart_matches_source);
            testCase.verifyEqual(info.dbg_size,'[286 1]');
            testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
            testCase.verifyEqual(info.C1_per_module_F,720e-6,AbsTol=eps);
        end
    end
end

function cycle = bridge_cycle(phiLevel,deltaLevel)
primary = zeros(50,1);
secondary = zeros(50,1);
legA = zeros(50,1);
legB = zeros(50,1);
for slot = 0:49
    [primary(slot+1),secondary(slot+1),legA(slot+1),legB(slot+1)] = ...
        v003_dab_eps_bridge_state(slot,phiLevel,deltaLevel,50);
end
cycle = struct('primary',primary,'secondary',secondary, ...
    'legA',legA,'legB',legB);
end

function row = fixture_latch(fixture,id)
row = fixture(fixture.fixture_id == id & fixture.event_role == "latch",:);
end

function result = predict_fixture(row,module,activePhi,activeDelta, ...
    candidatePhi,candidateDelta)
[pk1,pk2,p1,p2,b1,b2] = v003_dab_eps_candidate_predict_codegen( ...
    row.time_s,module,row.IdcL_A,row.Isec_A,row.Vpri_V,row.Vlv_V, ...
    activePhi,activeDelta,candidatePhi,candidateDelta);
result = struct('IpkPrimary_A',pk1,'IpkSecondary_A',pk2, ...
    'Pprimary_W',p1,'Psecondary_W',p2, ...
    'boundaryPrimary_A',b1,'boundarySecondaryRef_A',b2);
end

function result = checkpoint_plan(row)
iPrimary = row.IdcL_A*ones(1,24);
iSecondary = row.Isec_A*ones(1,24);
vPrimary = row.Vpri_V*ones(1,24);
phiActive = 3.0*ones(1,24);
phiPlan = phiActive;
delta = zeros(1,24);
[pPrimary,pSecondary,iPeakPrimary,iPeakSecondary,feasible,violation] = ...
    v003_dab_eps_plan_codegen(row.time_s,iPrimary,iSecondary,vPrimary, ...
    row.Vlv_V,phiActive,delta,phiPlan,delta,1.0,0.0,0.0,20.0e3);
result = struct('pPrimary',pPrimary,'pSecondary',pSecondary, ...
    'iPeakPrimary',iPeakPrimary,'iPeakSecondary',iPeakSecondary, ...
    'feasible',feasible,'violation',violation);
end

function result = s6_selector(fixture,vLvControl)
row = fixture_latch(fixture,"s6_module4_level3");
if nargin < 2
    vLvControl = row.Vlv_V;
end
vp = 833.0*ones(1,24); vp(4) = row.Vpri_V;
phi = 2.0*ones(1,24); phi(4) = 3.0;
delta = zeros(1,24);
pPrimary = 100.0e3*ones(1,24);
pSecondary = 99.0e3*ones(1,24);
peakPrimary = 200.0*ones(1,24);
peakSecondary = 205.0*ones(1,24);
pBal = (-41.0e3/23.0)*ones(1,24); pBal(4) = 41.0e3;
result = call_selector(row,4,vp,phi,delta,pPrimary,pSecondary, ...
    peakPrimary,peakSecondary,pBal,2.4e6,100.0e3,vLvControl,0.0);
end

function result = s8_selector(fixture,forceAllInfeasible,vLvControl)
row = fixture_latch(fixture,"s8_module14_level0");
if nargin < 3
    vLvControl = row.Vlv_V;
end
vp = 833.0*ones(1,24); vp(14) = row.Vpri_V;
phi = ones(1,24); phi(14) = 0.0;
delta = zeros(1,24);
pPrimary = 90.0e3*ones(1,24); pPrimary(14) = 0.0;
pSecondary = 89.0e3*ones(1,24); pSecondary(14) = 0.0;
peakPrimary = 200.0*ones(1,24);
peakSecondary = 205.0*ones(1,24);
iShift = 0.0;
if forceAllInfeasible
    peakPrimary(:) = 400.0;
    peakSecondary(:) = 420.0;
    iShift = 350.0;
end
pBal = (-7.0e3/23.0)*ones(1,24); pBal(14) = 7.0e3;
result = call_selector(row,14,vp,phi,delta,pPrimary,pSecondary, ...
    peakPrimary,peakSecondary,pBal,1.98e6,80.0e3, ...
    vLvControl,iShift);
end

function result = call_selector(row,module,vp,phi,delta,pPrimary, ...
    pSecondary,peakPrimary,peakSecondary,pBal,pLoad,pDelayed, ...
    vLvControl,iShift)
[phiBest,deltaBest,pk1,pk2,p1,p2,feasible,violation,fallback,cost] = ...
    v003_dab_eps_select_codegen(row.time_s,module,row.IdcL_A+iShift, ...
    row.Isec_A+iShift,vp,row.Vlv_V,vLvControl,phi(module),delta(module), ...
    phi,delta,pPrimary,pSecondary,peakPrimary,peakSecondary,pBal,7,1, ...
    0,0,20e3,pLoad,pLoad,pDelayed,800.0,2.8e6,12.48e-3,50e-6, ...
    1,2,0.002,0,0,60.0e3);
result = struct('phiLevel',phiBest,'deltaLevel',deltaBest, ...
    'IpkPrimary_A',pk1,'IpkSecondary_A',pk2, ...
    'Pprimary_W',p1,'Psecondary_W',p2,'feasible',logical(feasible), ...
    'currentViolation',violation,'fallbackResidual',fallback, ...
    'cost',cost,'vLvElectrical',row.Vlv_V,'vLvControl',vLvControl);
end

function snapshot = gate_snapshot(t)
quantum = 2.0*pi*20.0e3*1.0e-6;
[g1,g2,g3,g4] = dab_eps_gates(t,20.0e3, ...
    3.0*quantum*ones(1,24),2.0*ones(1,24),0.0,1.0e-6,50);
snapshot = struct('module1',[g1(1) g2(1) g3(1) g4(1)], ...
    'module2',[g1(2) g2(2) g3(2) g4(2)]);
end

function snapshot = mapped_gate_snapshot(electricalPhiLevel)
quantum = 2.0*pi*20.0e3*1.0e-6;
[g1,g2,g3,g4] = dab_eps_gates(0.0,20.0e3, ...
    electricalPhiLevel*quantum*ones(1,24),zeros(1,24),0.0,1.0e-6,50);
snapshot = struct('primary',[g1(1) g2(1)], ...
    'secondary',[g3(1) g4(1)]);
end

function evidence = e1_port_evidence()
plant = v003_e1_eps_plant();
load_system(plant.modelFile);
cleanup = onCleanup(@() close_system(plant.modelName,0));
root = sfroot;
machine = root.find('-isa','Stateflow.Machine','Name',plant.modelName);
charts = machine.find('-isa','Stateflow.EMChart');
chart = charts(arrayfun(@(x) contains(x.Script,'PWMAP1') && ...
    contains(x.Script,'DABPWM1'),charts));
data = chart.find('-isa','Stateflow.Data','Name','IdcSec');
handles = get_param(chart.Path,'PortHandles');
line = get_param(handles.Inport(21),'Line');
sourcePort = get_param(get_param(line,'SrcPortHandle'),'PortNumber');
measurement = [plant.modelName ...
    '/Solid-state Transformer/DAB1/DAB1/Secondary Current Measurement'];
connectivity = get_param(measurement,'PortConnectivity');
left = string(getfullname(connectivity(2).DstBlock(1)));
right = string(arrayfun(@getfullname,connectivity(3).DstBlock, ...
    'UniformOutput',false));
evidence = struct('controllerPort',data.Port, ...
    'controllerSize',data.Props.Array.Size,'sourcePort',sourcePort, ...
    'referenceBlock',get_param(measurement,'ReferenceBlock'), ...
    'leftIsTransformer',contains(left,'Linear Transformer'), ...
    'rightIsBridge',any(contains(right,'IGBT')));
clear cleanup
end

function result = production_isolation(repoRoot)
productionController = fullfile(repoRoot,'controllers', ...
    'SST_Controller_v003_ac2_energy_trajectory.m');
e1Controller = fullfile(repoRoot,'controllers','SST_Controller_v003_e1_eps.m');
productionModelRelative = fullfile('models', ...
    'TFFMMC_fullMMC_ISOPDAB_v003_ac2_energy_trajectory_no_mvdc.slx');
productionControllerRelative = fullfile('controllers', ...
    'SST_Controller_v003_ac2_energy_trajectory.m');
command = sprintf('git -C "%s" diff --quiet fe609488 -- "%s" "%s"', ...
    repoRoot,productionControllerRelative,productionModelRelative);
[status,~] = system(command);
productionText = fileread(productionController);
e1Text = fileread(e1Controller);
result = struct('gitClean',status == 0, ...
    'first256DbgEqual',isequal(dbg_lines(productionText),dbg_lines(e1Text)), ...
    'productionDbgSize',dbg_size(productionText), ...
    'e1DbgSize',dbg_size(e1Text), ...
    'primaryPowerDbgMapped',contains(e1Text, ...
    'DBG(285) = epsPpredPrimaryDbg;'), ...
    'secondaryPowerDbgMapped',contains(e1Text, ...
    'DBG(286) = epsPpredSecondaryDbg;'));
end

function lines = dbg_lines(source)
allLines = splitlines(string(source));
tokens = regexp(allLines,'DBG\((\d+)\)','tokens','once');
index = cellfun(@token_index,tokens);
lines = allLines(index >= 1 & index <= 256);
end

function value = token_index(token)
value = NaN;
if ~isempty(token)
    value = str2double(token{1});
end
end

function value = dbg_size(source)
token = regexp(source,'DBG\s*=\s*zeros\((\d+),1\)','tokens','once');
value = str2double(token{1});
end
