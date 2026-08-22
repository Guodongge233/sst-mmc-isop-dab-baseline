function map = v003_4cell_powergui_state_map(physicalState,stateNames)
%V003_4CELL_POWERGUI_STATE_MAP Map logged DAB quantities to SPS states.

n = 833.0/800.0;
N = 4;
required = {'Vlv_V','Vpri_V','IdcL_A','Isec_A'};
for index = 1:numel(required)
    assert(isfield(physicalState,required{index}), ...
        'V003:SolverConv:StateField', ...
        'Physical state is missing %s.',required{index});
end
Vpri = reshape(physicalState.Vpri_V,1,[]);
IdcL = reshape(physicalState.IdcL_A,1,[]);
Isec = reshape(physicalState.Isec_A,1,[]);
assert(numel(Vpri) == N && numel(IdcL) == N && numel(Isec) == N, ...
    'V003:SolverConv:StateWidth','Expected four DAB module states.');
Imag = IdcL-Isec/n;
if isfield(physicalState,'Imag_A')
    recordedImag = reshape(physicalState.Imag_A,1,[]);
    assert(numel(recordedImag) == N && ...
        max(abs(recordedImag-Imag)) <= 1.0e-9, ...
        'V003:SolverConv:ImagIdentity', ...
        'Imag must satisfy IdcL-Isec/n for every module.');
end

if nargin < 2
    stateNames = canonical_discrete_state_names();
else
    stateNames = reshape(stateNames,[],1);
end
assert(numel(stateNames) == 17, ...
    'V003:SolverConv:IndependentStateCount', ...
    'Expected exactly 17 SPS independent states.');
stateValues = zeros(17,1);
units = cell(17,1);
physicalSignal = cell(17,1);
equation = cell(17,1);
injectionApi = cell(17,1);

seen = zeros(1,5);
for index = 1:numel(stateNames)
    name = stateNames{index};
    token = regexp(name, ...
        '^Uc_ISOP_DAB_4/DAB(\d+)/Series RLC Branch1$','tokens','once');
    if ~isempty(token)
        module = str2double(token{1});
        assert(module >= 1 && module <= N, ...
            'V003:SolverConv:LvdcStateModule','Invalid LVdc state name.');
        stateValues(index) = physicalState.Vlv_V;
        units{index} = 'V';
        physicalSignal{index} = 'common LVdc';
        equation{index} = sprintf('x(%d)=Vlv',index);
        injectionApi{index} = 'RLC mask Setx0/InitialVoltage';
        seen(1) = seen(1)+1;
        continue
    end
    token = regexp(name, ...
        '^Uc_ISOP_DAB_4/DAB(\d+)/Series RLC Branch2$','tokens','once');
    if ~isempty(token)
        module = str2double(token{1});
        stateValues(index) = Vpri(module);
        units{index} = 'V';
        physicalSignal{index} = sprintf('Vpri(%d)',module);
        equation{index} = sprintf('x(%d)=Vpri(%d)',index,module);
        injectionApi{index} = 'RLC mask Setx0/InitialVoltage';
        seen(2) = seen(2)+1;
        continue
    end
    token = regexp(name, ...
        '^Il_(winding_1|winding_2|Lm): ISOP_DAB_4/DAB(\d+)/Linear Transformer$', ...
        'tokens','once');
    assert(~isempty(token),'V003:SolverConv:UnknownIndependentState', ...
        'Unmapped SPS independent state: %s.',name);
    stateType = token{1};
    module = str2double(token{2});
    switch stateType
        case 'winding_1'
            stateValues(index) = IdcL(module);
            physicalSignal{index} = sprintf('IdcL(%d)',module);
            equation{index} = sprintf('x(%d)=IdcL(%d)',index,module);
            seen(3) = seen(3)+1;
        case 'winding_2'
            stateValues(index) = -Isec(module);
            physicalSignal{index} = sprintf('-Isec(%d)',module);
            equation{index} = sprintf('x(%d)=-Isec(%d)',index,module);
            seen(4) = seen(4)+1;
        otherwise
            stateValues(index) = Imag(module);
            physicalSignal{index} = sprintf('ImagDab(%d)',module);
            equation{index} = sprintf( ...
                'x(%d)=IdcL(%d)-Isec(%d)/n',index,module,module);
            seen(5) = seen(5)+1;
    end
    units{index} = 'A';
    injectionApi{index} = 'powergui UserData.BlockInitialState';
end
assert(isequal(seen,[1 4 4 4 4]), ...
    'V003:SolverConv:StateMultiplicity', ...
    'Expected one LVdc and four states of every module state family.');

map = struct('schema','v003_4cell_powergui_state_map_v1', ...
    'complete',all(isfinite(stateValues)), ...
    'independent_state_count',numel(stateValues), ...
    'dependent_state_count',7, ...
    'turns_ratio_primary_secondary',n, ...
    'state_names',{stateNames},'state_values',stateValues, ...
    'units',{units},'physical_signal',{physicalSignal}, ...
    'equation',{equation},'injection_api',{injectionApi}, ...
    'imag_identity','ImagDab=IdcL-Isec/n', ...
    'dependent_state_policy', ...
    ['three parallel LVdc capacitor voltages and four external IdcL ' ...
    'branch currents are algebraically reconstructed by SPS']);
end

function names = canonical_discrete_state_names()
names = cell(17,1);
names{1} = 'Uc_ISOP_DAB_4/DAB1/Series RLC Branch1';
for module = 1:4
    names{1+module} = sprintf( ...
        'Uc_ISOP_DAB_4/DAB%d/Series RLC Branch2',module);
    base = 6+3*(module-1);
    transformer = sprintf('ISOP_DAB_4/DAB%d/Linear Transformer',module);
    names{base} = ['Il_winding_1: ' transformer];
    names{base+1} = ['Il_winding_2: ' transformer];
    names{base+2} = ['Il_Lm: ' transformer];
end
end
