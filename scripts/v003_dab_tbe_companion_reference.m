function result = v003_dab_tbe_companion_reference( ...
    xLast,xD,uLast,uCurrent,AsOld,BsOld,AsNew,BsNew,topologyChanged)
%V003_DAB_TBE_COMPANION_REFERENCE Literal R2024b SPS source transcript.
%
% This desktop reference intentionally receives the discrete SPS matrices.
% It does not call, or algebraically copy, the reduced code-generation helper.

identity = eye(size(AsOld));
if topologyChanged
    xkm12 = ((AsOld+identity)/2.0)*xLast+(BsOld/2.0)*uLast;
    xkp12 = ((AsNew+identity)/2.0)*xD+(BsNew/2.0)*uCurrent;
    xobs = 0.5*(xkm12+xkp12);
    xnext = ((AsNew+identity)/2.0)*xkp12+(BsNew/2.0)*uCurrent;
else
    xkm12 = NaN(size(xD));
    xkp12 = NaN(size(xD));
    xobs = xD;
    xnext = AsNew*xD+BsNew*uCurrent;
end
result = struct('xkm12',xkm12,'xkp12',xkp12,'xobs',xobs, ...
    'xnext',xnext,'xLastNext',xD,'xDNext',xnext, ...
    'topology_changed',logical(topologyChanged));
end
