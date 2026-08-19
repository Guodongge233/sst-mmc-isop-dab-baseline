classdef test_v003_s8_sps_state_current < matlab.unittest.TestCase
    properties (SetAccess = private)
        RepoRoot
    end

    methods (TestClassSetup)
        function addRepositoryToPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            folders = {root,fullfile(root,'configs'), ...
                fullfile(root,'controllers'),fullfile(root,'scripts'), ...
                fullfile(root,'init'),fullfile(root,'loads'), ...
                fullfile(root,'models')};
            for index = 1:numel(folders)
                testCase.applyFixture( ...
                    matlab.unittest.fixtures.PathFixture(folders{index}));
            end
            testCase.RepoRoot = root;
        end
    end

    methods (Test)
        function testS8CaseDiffersFromS6OnlyByIdentity(testCase)
            s6 = v003_ac2_minimal_cases( ...
                'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast');
            s8 = v003_s8_sps_state_current_case();
            comparableS8 = rmfield(s8,{'id','label','candidateVariant'});
            comparableS6 = rmfield(s6,{'id','label','candidateVariant'});
            testCase.verifyEqual(comparableS8,comparableS6);
            testCase.verifyEqual(s8.id, ...
                'S8_ac2_sps_state_current_0p52s_520uF');
            testCase.verifyEqual(s8.candidateVariant,'s8_sps_state_current');
            testCase.verifyEqual(s8.C2_F,520e-6,'AbsTol',eps);
            testCase.verifyEqual(s8.stopTime_s,0.52,'AbsTol',eps);
        end

        function testIsolatedRouteAndCapacitance(testCase)
            cfg = v003_s8_sps_state_current_case();
            plant = v003_s8_sps_state_current_plant();
            [configured,values,mechanism] = ...
                configure_v003_ac2_minimal_case(plant,struct(),cfg);
            golden = v003_ac2_energy_trajectory_plant();
            testCase.verifyLessThanOrEqual(strlength(plant.modelName),58);
            testCase.verifyNotEqual(plant.modelName,golden.modelName);
            testCase.verifyNotEqual(plant.controllerFile, ...
                golden.controllerFile);
            testCase.verifyEqual(configured.Clv_eq_F,12.48e-3, ...
                'AbsTol',eps);
            testCase.verifyEqual(values.FF_LvCapEstimate,12.48e-3, ...
                'AbsTol',eps);
            testCase.verifyEqual(mechanism, ...
                ['Boundary-normalized SPS candidate-current prediction ' ...
                'with feasible-first overcurrent handling.']);
        end

        function testPhysicalParametersMatchModelGetParam(testCase)
            plant = v003_s8_sps_state_current_plant();
            load_system(plant.modelFile);
            cleanup = onCleanup(@() close_system(plant.modelName,0));
            sst = [plant.modelName '/Solid-state Transformer'];
            mask = Simulink.Mask.get(sst);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('L1').Value),2.5e-6,'AbsTol',eps);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('TL1').Value),5.3e-6,'AbsTol',eps);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('TL2').Value),5.0e-6,'AbsTol',eps);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('TR1').Value),5.0e-3,'AbsTol',eps);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('TR2').Value),4.8e-3,'AbsTol',eps);
            testCase.verifyEqual(str2double( ...
                mask.getParameter('Tf').Value),20.0e3,'AbsTol',eps);
            modelRatio = str2double(mask.getParameter('TV1').Value)/ ...
                str2double(mask.getParameter('TV2').Value);
            testCase.verifyEqual(modelRatio,833.0/800.0, ...
                'AbsTol',eps);
            branch = [sst '/DAB1/DAB1/Series RLC Branch'];
            transformer = [sst '/DAB1/DAB1/Linear Transformer'];
            switchBlock = [sst '/DAB1/DAB1/IGBT//Diode'];
            testCase.verifyEqual(get_param(branch,'BranchType'),'L');
            testCase.verifyEqual(get_param(branch,'Inductance'),'L1');
            testCase.verifyEqual(get_param(transformer,'UNITS'),'SI');
            testCase.verifyEqual(strtrim(get_param( ...
                transformer,'winding1')),'[TV1 TR1 TL1]');
            testCase.verifyEqual(strtrim(get_param( ...
                transformer,'winding2')),'[TV2 TR2 TL2]');
            testCase.verifyEqual(str2double(get_param( ...
                switchBlock,'Ron')),1.0e-3,'AbsTol',eps);
            switches = find_system([sst '/DAB1/DAB1'], ...
                'SearchDepth',1,'LookUnderMasks','all', ...
                'MaskType','IGBT/Diode');
            testCase.verifyNumElements(switches,8);
            switchRon = cellfun(@(block) str2double( ...
                get_param(block,'Ron')),switches);
            testCase.verifyEqual(switchRon,1.0e-3*ones(8,1), ...
                'AbsTol',eps);
            clear cleanup
        end

        function testCarrierPhaseInvariance(testCase)
            p = physical_parameters();
            dt = 1e-6;
            periodSteps = round(1.0/(p.fs*dt));
            activePhi = 2*p.phiQuantum;
            candidatePhi = 3*p.phiQuantum;
            vPri = 842.0;
            vLv = 800.0;
            boundaryCurrent = periodic_boundary_current( ...
                vPri,vLv,activePhi,p,dt);
            localSlot1 = 7;
            localSlot4 = 23;
            current1 = periodic_orbit_sample(boundaryCurrent,localSlot1, ...
                vPri,vLv,activePhi,p,dt);
            current4 = periodic_orbit_sample(boundaryCurrent,localSlot4, ...
                vPri,vLv,activePhi,p,dt);
            baseSample = 200000;
            offset4 = round(3*periodSteps/24);
            t1 = (baseSample+localSlot1)*dt;
            t4 = (baseSample+localSlot4-offset4)*dt;
            args1 = {1,24,current1,vPri,vLv,activePhi,candidatePhi, ...
                p.nState,p.L,p.R,p.fs,dt,0.0};
            args4 = {4,24,current4,vPri,vLv,activePhi,candidatePhi, ...
                p.nState,p.L,p.R,p.fs,dt,0.0};
            [pk1,rms1,b1,e1,~,steps1] = ...
                v003_dab_sps_boundary_propagator(t1,args1{:});
            [pk4,rms4,b4,e4,~,steps4] = ...
                v003_dab_sps_boundary_propagator(t4,args4{:});
            testCase.verifyGreaterThan(abs(current4-current1),1.0);
            testCase.verifyEqual(steps1,periodSteps-localSlot1);
            testCase.verifyEqual(steps4,periodSteps-localSlot4);
            testCase.verifyEqual([b1 b4], ...
                [boundaryCurrent boundaryCurrent],'AbsTol',1e-9);
            testCase.verifyEqual([pk4 rms4 e4], ...
                [pk1 rms1 e1],'AbsTol',1e-9);
        end

        function testExactRlUnitsAndRms(testCase)
            p = physical_parameters();
            matchedVlv = 833.0/p.nState;
            [peak,rmsCurrent,~,endCurrent,~,steps] = ...
                v003_dab_sps_boundary_propagator(0.2,1,24,100.0, ...
                833.0,matchedVlv,0.0,0.0,p.nState,p.L,p.R,p.fs,1e-6,0.0);
            period = 1.0/p.fs;
            expectedEnd = 100.0*exp(-p.R*period/p.L);
            expectedRms = 100.0*sqrt((1.0-exp( ...
                -2.0*p.R*period/p.L))/(2.0*p.R*period/p.L));
            testCase.verifyEqual(steps,0.0,'AbsTol',eps);
            testCase.verifyEqual(endCurrent,expectedEnd,'RelTol',1e-12);
            testCase.verifyEqual(rmsCurrent,expectedRms,'RelTol',1e-12);
            testCase.verifyEqual(peak,100.0,'AbsTol',1e-12);
            testCase.verifyEqual(p.L,13.2210078125e-6, ...
                'RelTol',1e-14);
            testCase.verifyEqual(p.R,0.014372570625, ...
                'RelTol',1e-14);
        end

        function testSegmentOrdering(testCase)
            p = physical_parameters();
            [~,~,~,~,~,steps,~,priState,secState] = ...
                v003_dab_sps_boundary_propagator(0.2,1,24,0.0,833.0, ...
                800.0,0.0,3*p.phiQuantum,p.nState,p.L,p.R,p.fs,1e-6,0.0);
            testCase.verifyEqual(steps,0.0);
            testCase.verifyEqual(priState(1:25),ones(1,25));
            testCase.verifyEqual(priState(26:50),-ones(1,25));
            testCase.verifyEqual(secState(1:3),-ones(1,3));
            testCase.verifyEqual(secState(4:28),ones(1,25));
            testCase.verifyEqual(secState(29:50),-ones(1,22));
        end

        function testSteadyOrbitAgreesWithSteadySps(testCase)
            p = physical_parameters();
            phi = 3*p.phiQuantum;
            [~,~,~,end0] = v003_dab_sps_boundary_propagator( ...
                0.2,1,24,0.0,851.888470764007,800.095131248129, ...
                phi,phi,p.nState,p.L,p.R,p.fs,1e-6,0.0);
            [~,~,~,end1] = v003_dab_sps_boundary_propagator( ...
                0.2,1,24,1.0,851.888470764007,800.095131248129, ...
                phi,phi,p.nState,p.L,p.R,p.fs,1e-6,0.0);
            mapGain = end1-end0;
            periodicCurrent = end0/(1.0-mapGain);
            [steady,state] = v003_dab_sps_state_current_predict( ...
                0.2,1,24,periodicCurrent,p.nState*periodicCurrent, ...
                851.888470764007,800.095131248129,phi,phi,1.0,0.0, ...
                0.0,p.nSteady,p.nState,13.225347e-6,p.L,p.R,p.fs,1e-6);
            testCase.verifyEqual(state,steady,'RelTol',0.02);
        end

        function testModule4EventIsEnveloped(testCase)
            [snapshot,parameters] = event_fixture(testCase.RepoRoot);
            [steady,state,fused,rmsCurrent,steadySec,stateSec,fusedSec] = ...
                v003_dab_sps_state_current_predict( ...
                snapshot.time_s,4,24,snapshot.IdcL_A(4), ...
                snapshot.Isec_A(4),snapshot.Vpri_V(4),snapshot.Vlv_V, ...
                snapshot.phiActive_rad(4),3* ...
                (2*pi*parameters.fs_Hz*parameters.gateTimeStep_s), ...
                parameters.phaseSign,parameters.phiBias_rad, ...
                parameters.secondaryShift_cycles,parameters.nPriSec, ...
                parameters.nState,parameters.Lsigma_H,parameters.Lstate_H, ...
                parameters.Rstate_Ohm,parameters.fs_Hz, ...
                parameters.gateTimeStep_s);
            testCase.verifyEqual(steady,206.497252201182,'AbsTol',1e-9);
            testCase.verifyEqual(state,290.920156769136,'AbsTol',1e-9);
            testCase.verifyEqual(fused,state,'AbsTol',eps);
            testCase.verifyGreaterThanOrEqual(fused,287.791793186064);
            testCase.verifyEqual(rmsCurrent,203.905727055606, ...
                'AbsTol',1e-9);
            testCase.verifyEqual(steadySec,parameters.nPriSec*steady, ...
                'AbsTol',1e-10);
            testCase.verifyEqual(stateSec,parameters.nState*state, ...
                'AbsTol',1e-10);
            testCase.verifyEqual(fusedSec,max(steadySec, ...
                parameters.nState*fused), ...
                'AbsTol',1e-10);
        end

        function testModule4CandidateBecomesInfeasible(testCase)
            [snapshot,parameters] = event_fixture(testCase.RepoRoot);
            [candidates,~] = ...
                v003_dab_s8_candidate_replay_core(snapshot,parameters);
            old = candidates(candidates.chosen_steady,:);
            selected = candidates(candidates.chosen_s8,:);
            testCase.verifyEqual(old.module,4);
            testCase.verifyEqual(old.candidate_action,"increase");
            testCase.verifyEqual(old.candidate_level,3);
            testCase.verifyEqual(old.total_cost,0.070562165668894, ...
                'AbsTol',1e-14);
            testCase.verifyFalse(old.current_feasible);
            testCase.verifyEqual(old.Ipk_state_A,290.920156769136, ...
                'AbsTol',1e-9);
            testCase.verifyTrue(selected.current_feasible);
            testCase.verifyEqual(selected.module,2);
            testCase.verifyEqual(selected.candidate_action,"increase");
        end

        function testFeasibleFirstAndAllInfeasibleFallback(testCase)
            feasibleBeatsCheaperUnsafe = ...
                v003_dab_feasible_first_better(true,0.0,100.0,true, ...
                false,0.001,0.0);
            unsafeCannotBeatFeasible = ...
                v003_dab_feasible_first_better(false,0.001,0.0,true, ...
                true,0.0,100.0);
            lowerViolationWins = v003_dab_feasible_first_better( ...
                false,0.01,100.0,true,false,0.02,0.0);
            equalViolationUsesCost = v003_dab_feasible_first_better( ...
                false,0.02,1.0,true,false,0.02,2.0);
            testCase.verifyTrue(feasibleBeatsCheaperUnsafe);
            testCase.verifyFalse(unsafeCannotBeatFeasible);
            testCase.verifyTrue(lowerViolationWins);
            testCase.verifyTrue(equalViolationUsesCost);
        end

        function testControllerUsesOnlyS8SharedPredictor(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_s8_sps_state_current.m'));
            testCase.verifyTrue(contains(source, ...
                'v003_dab_sps_state_current_predict'));
            testCase.verifyTrue(contains(source, ...
                'v003_dab_feasible_first_better'));
            testCase.verifyFalse(contains(source, ...
                'v003_dab_state_current_peak_core'));
            testCase.verifyFalse(contains(source,'0.4567'));
            testCase.verifyTrue(contains(source, ...
                'persistent phiNext phiActive carrierCycleLast'));
            testCase.verifyFalse(contains(source,'candidateDebugHold'));
            testCase.verifyFalse(contains(source,'s8CandidateDebug'));
        end

        function testDbgSemanticsMatchGolden(testCase)
            s8Source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_s8_sps_state_current.m'));
            goldenSource = fileread(fullfile(testCase.RepoRoot, ...
                'controllers','SST_Controller_v003_ac2_energy_trajectory.m'));
            testCase.verifyEqual(controller_dbg_block(s8Source), ...
                controller_dbg_block(goldenSource));
            testCase.verifyTrue(contains(s8Source,'DBG(40) = pDabModel;'));
            testCase.verifyTrue(contains(s8Source, ...
                'DBG(43) = pDabBridgePrimaryDiagnostic;'));
            testCase.verifyTrue(contains(s8Source, ...
                'DBG(44) = pDabBridgeSecondaryDiagnostic;'));
            testCase.verifyTrue(contains(s8Source, ...
                'DBG(63) = dabModeMarker;'));
        end

        function testS8ChartMatchesSource(testCase)
            info = sync_v003_ac2_minimal_readonly( ...
                v003_s8_sps_state_current_plant());
            testCase.verifyTrue(info.chart_matches_source);
            testCase.verifyEqual(info.dbg_size,'[256 1]');
            testCase.verifyFalse(info.dedicated_mvdc_capacitor_present);
        end
    end
end

function p = physical_parameters()
p.nSteady = 25.0/24.0;
p.nState = 833.0/800.0;
p.fs = 20.0e3;
p.phiQuantum = 2.0*pi*p.fs*1.0e-6;
p.L = 2.5e-6+5.3e-6+p.nState^2*5.0e-6;
p.R = 5.0e-3+2.0e-3+p.nState^2*(4.8e-3+2.0e-3);
end

function current = periodic_boundary_current(vPri,vLv,phi,p,dt)
periodSteps = round(1.0/(p.fs*dt));
decay = exp(-p.R*dt/p.L);
zeroEnd = periodic_orbit_sample(0.0,periodSteps,vPri,vLv,phi,p,dt);
current = zeroEnd/(1.0-decay^periodSteps);
end

function current = periodic_orbit_sample( ...
    initialCurrent,stepCount,vPri,vLv,phi,p,dt)
periodSteps = round(1.0/(p.fs*dt));
shiftSamples = round(phi/p.phiQuantum);
decay = exp(-p.R*dt/p.L);
current = initialCurrent;
for step = 0:(stepCount-1)
    primaryState = test_bridge_state(step,periodSteps);
    secondaryState = test_bridge_state(step-shiftSamples,periodSteps);
    appliedVoltage = primaryState*vPri-secondaryState*p.nState*vLv;
    equilibrium = appliedVoltage/p.R;
    current = equilibrium+(current-equilibrium)*decay;
end
end

function state = test_bridge_state(sampleIndex,periodSteps)
slot = sampleIndex-periodSteps*floor(sampleIndex/periodSteps);
if slot < ceil(0.5*periodSteps)
    state = 1.0;
else
    state = -1.0;
end
end

function block = controller_dbg_block(source)
firstIndex = strfind(source,'DBG(1)');
lastIndex = strfind(source,'DBG(256) =');
assert(isscalar(firstIndex) && isscalar(lastIndex));
lineEnd = regexp(source(lastIndex:end),'\r?\n','once');
block = source(firstIndex:lastIndex+lineEnd-2);
end

function [snapshot,parameters] = event_fixture(repoRoot)
fileName = fullfile(repoRoot,'results','repaired_v003', ...
    'S6_ac2_energy_trajectory_0p52s_520uF_fixed_forecast', ...
    'S6_sps_candidate_replay_report.json');
fixture = jsondecode(fileread(fileName));
snapshot = fixture.snapshot;
parameters = fixture.parameters;
plant = v003_ac2_minimal_plant();
parameters.phaseSign = 1.0;
parameters.phiBias_rad = 0.0;
parameters.secondaryShift_cycles = 0.0;
parameters.nState = plant.DAB_transformer_primary_V/ ...
    plant.DAB_transformer_secondary_V;
parameters.Lstate_H = plant.DAB_external_inductance_H+ ...
    plant.DAB_primary_leakage_H+parameters.nState^2* ...
    plant.DAB_secondary_leakage_H;
parameters.Rstate_Ohm = plant.DAB_primary_resistance_Ohm+ ...
    2.0*plant.DAB_switch_on_resistance_Ohm+parameters.nState^2* ...
    (plant.DAB_secondary_resistance_Ohm+ ...
    2.0*plant.DAB_switch_on_resistance_Ohm);
parameters.primaryFeasibleLimit_A = ...
    plant.DAB_module_peak_current_limit_A;
parameters.secondaryFeasibleLimit_A = ...
    plant.DAB_secondary_peak_current_limit_A;
end
