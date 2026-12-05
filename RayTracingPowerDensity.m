function density = RayTracingPowerDensity(geometry, feed, phys, rho)
%RAYTRACINGPOWERDENSITY Evaluate far-field Gaussian normal power density.
%
%   The analytic scalar expression is exactly equivalent to constructing
%   E and H and evaluating 0.5*real(E x conj(H)), but avoids complex
%   three-component arrays. Polarization does not alter the total ideal
%   Gaussian far-field power density.

    rho = double(rho(:));
    phi = zeros(size(rho));
    points = geometry.point_global(rho, phi);
    normals = geometry.normal_global(rho, phi);
    feed_position = feed.position(:).';

    scale = GaussianFeedScale(feed.taper_db,feed.deg,phys,4*pi);
    k = double(phys.k);
    eta_0 = double(phys.eta_0_imp);

    density = cpu_density(points, normals, feed_position, ...
        scale, k, eta_0);
end

function density = cpu_density(points, normals, feed_position, ...
        scale, k, eta_0)

    ray_vectors = bsxfun(@minus, points, feed_position);
    ray_length = sqrt(sum(ray_vectors .^ 2, 2));
    ray_direction = bsxfun(@rdivide, ray_vectors, ray_length);
    theta = atan2(hypot(ray_vectors(:,1),ray_vectors(:,2)),ray_vectors(:,3));
    normal_projection = abs(sum(ray_direction .* normals, 2));
    amplitude_squared = GaussianFarEnvelope(scale,theta,ray_length,k).^2;
    density = amplitude_squared .* normal_projection ./ (2 .* eta_0);
end
