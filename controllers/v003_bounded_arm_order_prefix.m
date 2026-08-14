function [order,prefix] = v003_bounded_arm_order_prefix( ...
    vc,iArm,statePrevious,N)
%#codegen
% Keep the inserted set ahead of bypassed modules, then rank each group by
% the normal capacitor-balancing priority. Prefixes at nPrevious-1,
% nPrevious, and nPrevious+1 therefore change at most one module.

v = zeros(1,N);
state = zeros(1,N);
for k = 1:N
    v(k) = real(vc(k));
    state(k) = double(real(statePrevious(k)) >= 0.5);
end

if real(iArm) >= 0.0
    score = v;
else
    score = -v;
end
groupGap = 2.0*max(max(abs(v)),1.0)+1.0;
for k = 1:N
    if state(k) < 0.5
        score(k) = score(k)+groupGap;
    end
end
[~,order] = sort(score,'ascend');

prefix = zeros(1,N+1);
for k = 1:N
    prefix(k+1) = prefix(k)+v(order(k));
end
end
