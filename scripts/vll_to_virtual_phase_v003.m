function [va,vb,vc,closure] = vll_to_virtual_phase_v003(vab,vbc,vca)
%VLL_TO_VIRTUAL_PHASE_V003 Reconstruct zero-sequence-free phase voltages.

closure = (vab + vbc + vca)/3.0;
vabClosed = vab - closure;
vbcClosed = vbc - closure;
vcaClosed = vca - closure;

va = (vabClosed - vcaClosed)/3.0;
vb = (vbcClosed - vabClosed)/3.0;
vc = (vcaClosed - vbcClosed)/3.0;

zeroSequence = (va + vb + vc)/3.0;
va = va - zeroSequence;
vb = vb - zeroSequence;
vc = vc - zeroSequence;
end
