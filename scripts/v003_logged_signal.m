function [t,data] = v003_logged_signal(out,name)
%V003_LOGGED_SIGNAL Read a To Workspace timeseries with time in rows.
signal = out.get(name);
if isempty(signal)
    error('V003:Logs:Missing','Simulation output %s is missing.',name);
end
t = signal.Time(:);
data = squeeze(signal.Data);
if isvector(data)
    data = data(:);
elseif size(data,1) ~= numel(t)
    data = data.';
end
if size(data,1) ~= numel(t)
    error('V003:Logs:Shape','Cannot align %s data with time.',name);
end
end
