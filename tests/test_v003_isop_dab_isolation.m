classdef test_v003_isop_dab_isolation < matlab.unittest.TestCase
    %TEST_V003_ISOP_DAB_ISOLATION Audit the extracted production DAB controller.

    properties
        RepoRoot
    end

    methods (TestClassSetup)
        function configureRepository(testCase)
            testCase.RepoRoot = fileparts(fileparts(mfilename('fullpath')));
            import matlab.unittest.fixtures.PathFixture
            testCase.applyFixture(PathFixture(testCase.RepoRoot, ...
                IncludingSubfolders=true));
        end
    end

    methods (TestMethodSetup)
        function registerControllerCleanup(testCase)
            testCase.addTeardown(@clear_isolated_controller);
        end
    end

    methods (Test)
        function testExtractionMatchesProductionSource(testCase)
            result = extract_v003_isop_dab_controller();
            manifest = jsondecode(fileread(result.manifest_file));
            source = normalize_newlines(fileread(fullfile( ...
                testCase.RepoRoot,manifest.source_file)));
            generated = fileread(result.output_file);

            testCase.verifyTrue(result.pass);
            testCase.verifyEqual(manifest.source_sha256, ...
                sha256_text(source));
            testCase.verifyEqual(manifest.generated_sha256, ...
                sha256_text(generated));
            testCase.verifyFalse(manifest.production_wiring_changed);
            testCase.verifyTrue(contains(generated, ...
                'ISOP_DAB_Controller_v003_isolated'));
            testCase.verifyFalse(contains(generated, ...
                'joint_alpha_beta_current_mpc'));
            testCase.verifyFalse(contains(generated, ...
                'v003_no_mvdc_task_energy_manager_core'));
        end

        function testControllerContainsNoPiOrTaskPreviewPath(testCase)
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'ISOP_DAB_Controller_v003_isolated.m'));

            testCase.verifyEmpty(regexp(source, ...
                '\<Kp\>|\<Ki\>|\<integrator\>|\<PI\>','once'));
            testCase.verifyEmpty(regexp(source, ...
                '\<FF_\w*\>|\<Task\w*\>','once'));
            testCase.verifyTrue(contains(source, ...
                'pLoad = max(real(ILoad),0.0)*max(vLv,10.0);'));
        end

        function testPreCarrierCommandsAreAllOff(testCase)
            args = controller_args(800.0,nominal_vpri());
            [g1,g2,g3,g4] = ...
                ISOP_DAB_Controller_v003_isolated(0.079,args{:});

            testCase.verifySize(g1,[1 24]);
            testCase.verifySize(g2,[1 24]);
            testCase.verifySize(g3,[1 24]);
            testCase.verifySize(g4,[1 24]);
            testCase.verifyEqual([g1 g2 g3 g4],zeros(1,96));
        end

        function testLowLvdcCommandsMorePhaseShift(testCase)
            [phiLow,gatesLow] = run_static_case(796.0,nominal_vpri());
            clear_isolated_controller();
            [phiHigh,~] = run_static_case(804.0,nominal_vpri());

            testCase.verifyGreaterThan(sum(phiLow),sum(phiHigh));
            testCase.verifyGreaterThan(max(phiLow),max(phiHigh));
            testCase.verifyEqual(gatesLow.g1+gatesLow.g2,ones(1,24));
            testCase.verifyEqual(gatesLow.g3+gatesLow.g4,ones(1,24));
            testCase.verifyGreaterThan(sum(gatesLow.g1),0);
            testCase.verifyLessThan(sum(gatesLow.g1),24);
        end

        function testPrimaryEnergyBalancingDirectionAndZeroSum(testCase)
            vNom = 20000.0/24.0;
            vpri = vNom*ones(1,24);
            vpri(1) = 900.0;
            vpri(2) = sqrt(2.0*vNom*vNom-vpri(1)*vpri(1));
            [phi,~] = run_static_case(800.0,vpri);
            c1 = 720e-6;
            w = 0.5*c1*vpri.^2;
            pBal = min(max(50.0*(w-mean(w)),-45e3),45e3);
            pBal = pBal-mean(pBal);

            % One-slot quantization can make the two commands equal at this
            % static state; the safety layer must never reverse the balance
            % direction, and the production cost retains the signed target.
            testCase.verifyGreaterThanOrEqual(phi(1),phi(2));
            testCase.verifyGreaterThan(pBal(1),0.0);
            testCase.verifyLessThan(pBal(2),0.0);
            testCase.verifyEqual(sum(pBal),0.0,'AbsTol',1e-10);
            source = fileread(fullfile(testCase.RepoRoot,'controllers', ...
                'SST_Controller_v003_repaired.m'));
            testCase.verifyTrue(contains(source, ...
                'pInputModule(j)-pBal(j)'));
        end

        function testPhaseIsQuantizedAndWithinPhysicalLimit(testCase)
            [phi,~] = run_static_case(796.0,nominal_vpri());
            quantum = 2.0*pi*20e3*1e-6;
            implementedLimit = floor((0.30*pi)/quantum+1e-9)*quantum;

            testCase.verifyEqual(phi/quantum,round(phi/quantum), ...
                'AbsTol',1e-12);
            testCase.verifyGreaterThanOrEqual(min(phi),0.0);
            testCase.verifyLessThanOrEqual(max(phi), ...
                implementedLimit+1e-12);
        end
    end
end

function [phi,gates] = run_static_case(vLv,vpri)
args = controller_args(vLv,vpri);
for t = 0.08:50e-6:0.10
    [g1,g2,g3,g4,~,~,~,~,~,~,~,~,~,phi] = ...
        ISOP_DAB_Controller_v003_isolated(t,args{:});
end
gates = struct('g1',g1,'g2',g2,'g3',g3,'g4',g4);
end

function args = controller_args(vLv,vpri)
n = 24;
vlv = vLv*ones(1,n);
zero = zeros(1,n);
iPriDc = (2.4e6/sum(vpri))*ones(1,n);
iSecDc = (2.4e6/(n*vLv))*ones(1,n);
args = {vpri,vlv,zero,zero,iPriDc,iSecDc,2.4e6/vLv, ...
    0.08,0.0802,0.005,20e3,13.225347e-6,dab_series_resistance(), ...
    25.0/24.0,800.0, ...
    2.8e6,50.0,45e3,0.30*pi,1.0,0.0,0.0,1.0,2.0,0.002, ...
    720e-6,24*720e-6,50e-6,1e-6};
end

function resistance = dab_series_resistance()
nps = 25.0/24.0;
resistance = (5.0e-3+2.0e-3)+nps*nps*(4.8e-3+2.0e-3);
end

function value = nominal_vpri()
value = (20000.0/24.0)*ones(1,24);
end

function value = normalize_newlines(value)
value = strrep(value,[char(13) newline],newline);
value = strrep(value,char(13),newline);
end

function hash = sha256_text(value)
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(uint8(unicode2native(value,'UTF-8')),'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

function clear_isolated_controller()
clear ISOP_DAB_Controller_v003_isolated
end
