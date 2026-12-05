function s = GaussianFeedScale(taper_db, angle_deg, phys, target_power)
%GAUSSIANFEEDSCALE Stable normalization of the original Gaussian pattern.
% scaled_norm multiplies exp(k*b*mu-shift); its unscaled counterpart can
% be unrepresentable even when the physical field is perfectly finite.
    if ~isreal(angle_deg) || ~isscalar(angle_deg) || ~isfinite(angle_deg) || ...
            angle_deg <= 0 || angle_deg >= 180 || ~isreal(taper_db) || ...
            ~isscalar(taper_db) || ~isfinite(taper_db)
        error('DRD:GaussianTaper','A finite taper and 0 < taper angle < 180 degrees are required.');
    end
    k=phys.k; eta=phys.eta_0_imp;
    if ~isreal(k) || ~isscalar(k) || ~isfinite(k) || k<=0 || ...
            ~isreal(eta) || ~isscalar(eta) || ~isfinite(eta) || eta<=0
        error('DRD:GaussianPhysics','Positive finite k and impedance are required.');
    end
    % Octave's sind reduces its argument modulo 360 even near zero.
    % The subtraction involved loses relative precision for tiny tapers.
    v=sin(angle_deg*(pi/360))^2;
    if angle_deg<90
        log_prefactor=log1p(-v);
    else
        log_prefactor=2*log(sin((180-angle_deg)*(pi/360)));
    end
    a=(log_prefactor-taper_db*(log(10)/20))/(2*v);
    if ~isfinite(a) || ~isfinite(a/k)
        error('DRD:GaussianRange','This taper parameter exceeds the floating-point range.');
    end
    s.kb=a; s.b=a/k; s.shift=abs(a); s.normalized=~isempty(target_power);
    if ~s.normalized
        s.shift=0; s.log_scaled_norm=0; s.norm_const=1; s.log_norm_const=0;
        s.unnormalized_power=NaN; s.log_unnormalized_power=NaN;
        return;
    end
    if ~isreal(target_power) || ~isscalar(target_power) || ~isfinite(target_power) || target_power<=0
        error('DRD:GaussianPower','target_power must be a positive finite scalar or empty.');
    end
    if abs(a)<32
        [mu,w]=lgwt(128,-1,1);
        log_integral=log(sum(w.*exp(2*(a.*mu-abs(a))).*(1+mu).^2));
    else
        % Exact antiderivative of (1+mu)^2 exp(2*a*mu-2*abs(a)).
        % The omitted exp(-4*abs(a)) tail is below double precision here.
        inv_x=0.5/abs(a); log_x=log(2)+log(abs(a));
        if a>0
            log_integral=log(4)-log_x+log1p(-inv_x+0.5*inv_x^2);
        else
            log_integral=log(2)-3*log_x;
        end
    end
    log_scaled_power=log(pi)-log(eta)-2*log(k)+log_integral;
    s.log_scaled_norm=0.5*(log(target_power)-log_scaled_power);
    s.log_norm_const=s.log_scaled_norm-s.shift;
    s.log_unnormalized_power=log_scaled_power+2*s.shift;
    s.norm_const=exp(s.log_norm_const);
    s.unnormalized_power=exp(s.log_unnormalized_power);
end
