function pattern = POConvergencePatternFromCartesian( ...
        E_xyz, theta_deg, phi_deg, phys, polarization_basis)
%POCONVERGENCEPATTERNFROMCARTESIAN Build a minimal comparison pattern.

    theta = theta_deg(:) * pi / 180;
    phi = phi_deg(:) * pi / 180;
    if size(E_xyz, 1) ~= numel(theta) || numel(theta) ~= numel(phi)
        error('The field and angular convergence grids must match.');
    end
    theta_hat = [ ...
        cos(theta) .* cos(phi), ...
        cos(theta) .* sin(phi), ...
        -sin(theta)];
    phi_hat = [-sin(phi), cos(phi), zeros(size(phi))];
    E_theta = sum(E_xyz .* theta_hat, 2);
    E_phi = sum(E_xyz .* phi_hat, 2);
    zero_field = complex(zeros(size(E_theta)));

    pattern = struct();
    pattern.theta_deg = theta_deg(:);
    pattern.phi_deg = phi_deg(:);
    pattern.phys = phys;
    pattern.E_feed_theta = zero_field;
    pattern.E_feed_phi = zero_field;
    pattern.E_sub_theta = E_theta;
    pattern.E_sub_phi = E_phi;
    pattern.E_main_theta = zero_field;
    pattern.E_main_phi = zero_field;
    pattern.E_total_theta = E_theta;
    pattern.E_total_phi = E_phi;
    pattern = ApplyPolarizationBasis( ...
        pattern, polarization_basis, phys);
end
