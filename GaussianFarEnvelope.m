function magnitude = GaussianFarEnvelope(s, theta, r, k)
%GAUSSIANFARENVELOPE Scalar Gaussian amplitude, before polarization/phase.
    if s.normalized
        if s.kb>=0
            exponent=-s.kb.*(2*sin(theta/2).^2);
        else
            exponent=s.kb.*(2*cos(theta/2).^2);
        end
    else
        exponent=s.kb.*cos(theta);
    end
    angular=1+cos(theta);
    % Near pi use the half angle to avoid cancellation; retain exact back null.
    near_back=angular<1e-6 & abs(theta)~=pi;
    angular(near_back)=2*cos(theta(near_back)/2).^2;
    magnitude=exp((s.log_scaled_norm-log(k))-log(r)+exponent+log(angular));
    if any(~isfinite(magnitude(:)))
        error('DRD:GaussianRange','Field amplitude exceeds the floating-point range; use a finite target power for a normalized feed.');
    end
end
