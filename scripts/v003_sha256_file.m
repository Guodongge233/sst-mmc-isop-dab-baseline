function hash = v003_sha256_file(fileName)
%V003_SHA256_FILE Return a lowercase SHA256 digest for a local file.
md = java.security.MessageDigest.getInstance('SHA-256');
fid = fopen(fileName,'rb');
if fid < 0
    error('V003:Hash:Read','Cannot read %s.',fileName);
end
cleanup = onCleanup(@() fclose(fid));
while true
    bytes = fread(fid,1024*1024,'*uint8');
    if isempty(bytes)
        break;
    end
    md.update(typecast(bytes,'int8'));
end
digest = typecast(md.digest(),'uint8');
hash = lower(reshape(dec2hex(digest,2).',1,[]));
end
