function hash = v003_controller_function_hash(fileName,functionName)
%V003_CONTROLLER_FUNCTION_HASH Hash one local function block in a controller.

source = fileread(fileName);
source = strrep(source,sprintf('\r\n'),sprintf('\n'));
source = strrep(source,sprintf('\r'),sprintf('\n'));
starts = regexp(source,'(?m)^function[ \t]','start');
stops = [starts(2:end)-1,numel(source)];
matches = false(size(starts));
for k = 1:numel(starts)
    block = source(starts(k):stops(k));
    lines = regexp(block,'\n','split');
    header = lines{1};
    lineIndex = 1;
    while endsWith(strtrim(lines{lineIndex}),'...') && ...
            lineIndex < numel(lines)
        lineIndex = lineIndex+1;
        header = [header sprintf('\n') lines{lineIndex}]; %#ok<AGROW>
    end
    matches(k) = contains(header,[functionName '(']);
end
assert(nnz(matches) == 1, ...
    'V003:FunctionHash:NotUnique', ...
    'Expected one local function named %s in %s.',functionName,fileName);
block = source(starts(matches):stops(matches));
digest = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(block,'UTF-8');
digest.update(typecast(bytes,'int8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end
