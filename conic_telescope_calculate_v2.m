function result = conic_telescope_calculate_v2(system_type, inputs)
%CONIC_TELESCOPE_CALCULATE_V2 Calculate Cassegrain/Gregorian/ring-focus data.
%
%   result = conic_telescope_calculate_v2(system_type, inputs)
%
%   system_type:
%       'cassegrain', 'gregorian', or 'ringfocus'
%
%   inputs fields:
%       D1              primary diameter [m]
%       f1_over_D1      primary f/D ratio [1]
%       D2              secondary diameter [m]
%       focus_distance  signed Zwischenfokus coordinate B [m]
%       half_angle_deg  secondary half angle phi2 [deg]
%       input_mode      'zwischenfokus' or 'halbwinkel'
%
%   Ring-focus interpretation:
%       D1              complete antenna diameter D = 2R [m]
%       f1_over_D1      overall antenna focal ratio f/D [1]
%       D2              subreflector diameter d = 2r [m]
%       focus_distance  feed-to-main vertex distance [m]
%       half_angle_deg  feed half angle v [deg]

    if nargin < 1 || isempty(system_type)
        system_type = 'cassegrain';
    end

    if nargin < 2
        inputs = struct();
    end

    system_type = normalize_system_type(system_type);
    defaults = default_inputs(system_type);
    frequency_hz = get_input(inputs, 'frequency_hz', 2e9);
    validate_positive('frequency_hz', frequency_hz);
    hole_in_main = get_logical_input(inputs, 'hole_in_main', false);

    if strcmp(system_type, 'ringfocus')
        result = calculate_ringfocus(inputs, defaults);
        result.inputs.hole_in_main = true;
        result = attach_physics(result, frequency_hz);
        return;
    end

    D1 = get_input(inputs, 'D1', defaults.D1);
    f1_over_D1 = get_input(inputs, 'f1_over_D1', defaults.f1_over_D1);
    D2 = get_input(inputs, 'D2', defaults.D2);
    focus_distance = get_input(inputs, 'focus_distance', defaults.focus_distance);
    half_angle_deg = get_input(inputs, 'half_angle_deg', NaN);
    input_mode = get_input(inputs, 'input_mode', 'zwischenfokus');
    input_mode = lower(char(input_mode));

    validate_positive('D1', D1);
    validate_positive('f1_over_D1', f1_over_D1);
    validate_positive('D2', D2);

    % Primary focal length.
    f1 = f1_over_D1 * D1;

    % Primary radius of curvature.
    RoC1 = 2 * f1;

    % Primary sagitta at the mirror rim.
    P1 = (D1 / 2)^2 / (4 * f1);

    % Secondary radius.
    D2_half = D2 / 2;

    % Primary cone height at the secondary rim.
    P2x = (f1 - P1) * D2 / D1;

    if strcmp(input_mode, 'halbwinkel')
        validate_positive('half_angle_deg', half_angle_deg);

        if strcmp(system_type, 'cassegrain')
            % Inverted feed-to-secondary-rim angle: phi2 = atan((D2/2)/(2c-P2x)).
            two_c = D2_half / tan(deg2rad_local(half_angle_deg)) + P2x;

            % Inverted focus coordinate: 2c = f1 - B.
            focus_distance = f1 - two_c;
        else
            % Inverted feed-to-secondary-rim angle: phi2 = atan((D2/2)/(2c+P2x)).
            two_c = D2_half / tan(deg2rad_local(half_angle_deg)) - P2x;

            % Inverted focus coordinate: 2c = f1 - B.
            focus_distance = f1 - two_c;
        end
    else
        % Use the manually entered Zwischenfokus position.
        input_mode = 'zwischenfokus';
    end

    if strcmp(system_type, 'cassegrain')
        % Distance between the two secondary construction foci.
        two_c = f1 - focus_distance;

        % Linear eccentricity c.
        c = two_c / 2;

        % Auxiliary quadratic coefficient.
        p_aux = -(c^2 + (c - P2x)^2 + D2_half^2);

        % Auxiliary product term.
        q_aux = c^2 * (c - P2x)^2;

        % Hyperbola a^2.
        a2 = -p_aux / 2 - safe_sqrt(p_aux^2 / 4 - q_aux);

        % Hyperbola semiaxis a.
        a = safe_sqrt(a2);

        % Hyperbola semiaxis b.
        b = safe_sqrt(c^2 - a2);

        % Secondary focus distance from the secondary vertex.
        f2 = c - a;

        % Eccentricity used by the magnification relation.
        E_magnification = c / a;

        % Geometric eccentricity is the same for this hyperbola.
        E_geometry = E_magnification;

        % Antenna magnification M.
        M = (two_c - f2) / f2;

        % Optical construction coordinates for the plotted secondary branch.
        output_focus_y = focus_distance;
        secondary_center_y = (f1 + output_focus_y) / 2;
        secondary_vertex_y = f1 - f2;
        secondary_edge_y = f1 - P2x;

        secondary_kind = 'Hyperbel';
    else
        % Distance between the two secondary construction foci.
        two_c = f1 - focus_distance;

        % Linear eccentricity c.
        c = two_c / 2;

        % Auxiliary quadratic coefficient.
        p_aux = -(c^2 + (c + P2x)^2 + D2_half^2);

        % Auxiliary product term.
        q_aux = c^2 * (c + P2x)^2;

        % Ellipse a^2 for the Gregorian geometry.
        a2 = -p_aux / 2 + safe_sqrt(p_aux^2 / 4 - q_aux);

        % Ellipse semiaxis a.
        a = safe_sqrt(a2);

        % Ellipse semiaxis b.
        b = safe_sqrt(a2 - c^2);

        % Secondary focus distance from the secondary vertex.
        f2 = a - c;

        % The magnification relation uses the reciprocal eccentricity.
        E_magnification = a / c;

        % Geometric eccentricity of the ellipse.
        E_geometry = c / a;

        % Antenna magnification M.
        M = (two_c + f2) / f2;

        % Optical construction coordinates for the plotted secondary branch.
        output_focus_y = focus_distance;
        secondary_center_y = (f1 + output_focus_y) / 2;
        secondary_vertex_y = f1 + f2;
        secondary_edge_y = f1 + P2x;

        secondary_kind = 'Ellipse';
    end

    % Secondary radius of curvature.
    RoC2 = b^2 / a;

    % User rule: secondary sagitta P2 is f2 minus P2x.
    P2 = f2 - P2x;

    % Conic constant associated with the magnification eccentricity.
    K_magnification = -(E_magnification^2);

    % Geometric conic constant for plotting and table output.
    K_geometry = -(E_geometry^2);

    % Antenna magnification m from the corresponding eccentricity.
    m = (E_magnification + 1) / (E_magnification - 1);

    % Effective focal length.
    F = M * f1;

    % Effective focal ratio.
    F_over_D1 = F / D1;

    % Directed angle from positive boresight at F1 to the main-reflector
    % rim. atan2(radial distance, axial target minus axial origin)
    % automatically distinguishes targets above and below F1.
    phi1 = atan2(D1 / 2, P1 - f1) * 180 / pi;

    if strcmp(system_type, 'cassegrain')
        % Feed-to-secondary-rim half angle for the plotted Cassegrain geometry.
        phi2 = atan(D2_half / (two_c - P2x)) * 180 / pi;
    else
        % Feed-to-secondary-rim half angle for the plotted Gregorian geometry.
        phi2 = atan(D2_half / (two_c + P2x)) * 180 / pi;
    end

    % Directed angle from positive boresight at the feed/output focus to
    % the outer main-reflector rim.
    feed_to_main_rim_half_angle = ...
        atan2(D1 / 2, P1 - output_focus_y) * 180 / pi;

    % Angular region between the secondary rim and the main-reflector rim.
    spillover_angle = feed_to_main_rim_half_angle - phi2;

    result = struct();
    result.system_type = system_type;
    result.secondary_kind = secondary_kind;

    result.inputs = struct();
    result.inputs.D1 = D1;
    result.inputs.f1_over_D1 = f1_over_D1;
    result.inputs.D2 = D2;
    result.inputs.focus_distance = focus_distance;
    result.inputs.half_angle_deg = phi2;
    result.inputs.input_mode = input_mode;
    result.inputs.hole_in_main = hole_in_main;

    result.parabola = struct();
    result.parabola.D1 = D1;
    result.parabola.D1_half = D1 / 2;
    result.parabola.F1 = f1;
    result.parabola.RoC1 = RoC1;
    result.parabola.P1 = P1;
    result.parabola.E = 1;
    result.parabola.K = -1;

    result.secondary = struct();
    result.secondary.D2 = D2;
    result.secondary.D2_half = D2_half;
    result.secondary.f2 = f2;
    result.secondary.RoC2 = RoC2;
    result.secondary.P2 = P2;
    result.secondary.sagitta_to_tip_height = [];
    result.secondary.rim_to_tip_height = abs(P2);
    result.secondary.P2x = P2x;
    result.secondary.E = E_geometry;
    result.secondary.K = K_geometry;
    result.secondary.E_magnification = E_magnification;
    result.secondary.K_magnification = K_magnification;
    result.secondary.a = a;
    result.secondary.b = b;
    result.secondary.c = c;
    result.secondary.two_a = 2 * a;
    result.secondary.two_c = two_c;
    secondary_axis = [0, 0, f1 - output_focus_y];
    secondary_axis = secondary_axis / norm(secondary_axis);
    result.secondary.axis_direction = secondary_axis;
    result.secondary.axis_angle_deg = acos(max(-1, min(1, ...
        secondary_axis(3)))) * 180 / pi;

    result.geometry = struct();
    result.geometry.primary_vertex_y = 0;
    result.geometry.primary_focus_y = f1;
    result.geometry.output_focus_y = output_focus_y;
    result.geometry.secondary_center_y = secondary_center_y;
    result.geometry.secondary_vertex_y = secondary_vertex_y;
    result.geometry.secondary_edge_y = secondary_edge_y;

    result.antenna = struct();
    result.antenna.m = m;
    result.antenna.M = M;
    result.antenna.F = F;
    result.antenna.F_over_D1 = F_over_D1;
    result.antenna.phi1 = phi1;
    result.antenna.phi2 = phi2;
    result.antenna.feed_to_main_rim_half_angle = feed_to_main_rim_half_angle;
    result.antenna.spillover_angle = spillover_angle;
    result.antenna.D1 = D1;
    result.antenna.f1_over_D1 = f1_over_D1;
    result.antenna.D2 = D2;
    result = attach_physics(result, frequency_hz);
end

function system_type = normalize_system_type(system_type)
    system_type = lower(char(system_type));
    if strcmp(system_type, 'kassegrain')
        system_type = 'cassegrain';
    elseif strcmp(system_type, 'gregory')
        system_type = 'gregorian';
    elseif strcmp(system_type, 'ringfokus') || ...
            strcmp(system_type, 'ring focus') || ...
            strcmp(system_type, 'ring focus gregorian')
        system_type = 'ringfocus';
    end

    if ~strcmp(system_type, 'cassegrain') && ...
            ~strcmp(system_type, 'gregorian') && ...
            ~strcmp(system_type, 'ringfocus')
        error('Unknown system_type. Use ''cassegrain'', ''gregorian'', or ''ringfocus''.');
    end
end

function defaults = default_inputs(system_type)
    defaults = struct();
    defaults.D1 = 10;

    if strcmp(system_type, 'cassegrain')
        defaults.f1_over_D1 = 0.35;
        defaults.D2 = 1;
        defaults.focus_distance = 1;
    elseif strcmp(system_type, 'gregorian')
        defaults.f1_over_D1 = 0.35;
        defaults.D2 = 1;
        defaults.focus_distance = 1;
    else
        defaults.f1_over_D1 = 0.32;
        defaults.D2 = 1.4;
        defaults.focus_distance = NaN;
        defaults.half_angle_deg = 55;
    end
end

function result = calculate_ringfocus(inputs, defaults)
%CALCULATE_RINGFOCUS Ring-focus Gregorian construction from D, d, f/D, and v.
%
%   The feed is fixed at P5 = (0, 0). Feed-to-main vertex distance and
%   feed half angle are alternative inputs and determine each other.

    D1 = get_input(inputs, 'D1', defaults.D1);
    overall_f_over_D = get_input(inputs, 'f1_over_D1', defaults.f1_over_D1);
    D2 = get_input(inputs, 'D2', defaults.D2);
    input_mode = lower(char(get_input(inputs, 'input_mode', 'halbwinkel')));

    validate_positive('D1', D1);
    validate_positive('f1_over_D1 (overall antenna f/D)', overall_f_over_D);
    validate_positive('D2', D2);

    f1 = overall_f_over_D * D1;

    R = D1 / 2;
    r = D2 / 2;

    if r >= R
        error('Ring focus requires Sub Diameter < Main Diameter.');
    end

    Rm = R - r;
    zm = Rm^2 / (4 * f1);

    if strcmp(input_mode, 'zwischenfokus')
        feed_to_main_distance = get_input(inputs, 'focus_distance', defaults.focus_distance);
        validate_positive('focus_distance (feed-to-main vertex distance)', ...
            feed_to_main_distance);

        % P5 remains at z=0; the main-reflector vertex P1 lies below it.
        z1 = -feed_to_main_distance;
        denominator = 2 * (z1 + f1 + f1 * r / Rm);

        if denominator <= 0
            error('Feed-to-main vertex distance is incompatible with the ring-focus geometry.');
        end

        v = 2 * atan(r / denominator);
        v_deg = v * 180 / pi;
    else
        input_mode = 'halbwinkel';
        v_deg = get_input(inputs, 'half_angle_deg', defaults.half_angle_deg);

        if ~isnumeric(v_deg) || ~isscalar(v_deg) || ~isfinite(v_deg) || ...
                v_deg <= 0 || v_deg >= 90
            error('half_angle_deg must be between 0 and 90 degrees for ring focus.');
        end

        v = deg2rad_local(v_deg);
        z1 = (r / tan(v / 2) - 2 * f1 * r / Rm) / 2 - f1;
        feed_to_main_distance = -z1;
    end

    % Design points from the ring-focus ground construction.
    z2 = z1 + zm;
    z3 = z1 + f1 + (f1 - zm) * r / Rm;
    z4 = r / tan(v);
    z5 = 0;
    z6 = z1 + f1;

    P1 = [r, z1];
    P2 = [R, z2];
    P3 = [0, z3];
    P4 = [r, z4];
    P5 = [0, z5];
    P6 = [r, z6];

    % Main reflector: parabola with vertex P1 and focus distance f1.
    RoC1 = 2 * f1;
    main_P = abs(z2 - z1);

    % Subreflector: ellipse with foci P5/P6 through P4.
    ellipse_length = norm(P4 - P5) + norm(P4 - P6);
    a = ellipse_length / 2;
    center = (P5 + P6) / 2;
    c = norm(P6 - P5) / 2;

    if a <= c
        error('The ring-focus inputs do not produce a real ellipse.');
    end

    b = safe_sqrt(a^2 - c^2);
    E_geometry = c / a;
    K_geometry = -(E_geometry^2);
    RoC2 = b^2 / a;
    f2 = a - c;

    % Sampled generating curves are stored for the rotated ring-focus plot.
    n_curve = 300;
    x_main = linspace(r, R, n_curve);
    z_main = z1 + (x_main - r).^2 / (4 * f1);

    e_major = (P6 - P5) / norm(P6 - P5);
    e_minor = [-e_major(2), e_major(1)];
    theta3 = atan2(dot(P3 - center, e_minor) / b, ...
        dot(P3 - center, e_major) / a);
    theta4 = atan2(dot(P4 - center, e_minor) / b, ...
        dot(P4 - center, e_major) / a);
    delta_theta = atan2(sin(theta4 - theta3), cos(theta4 - theta3));
    theta_sub = theta3 + linspace(0, delta_theta, n_curve);
    x_sub = center(1) + a * cos(theta_sub) * e_major(1) + ...
        b * sin(theta_sub) * e_minor(1);
    z_sub = center(2) + a * cos(theta_sub) * e_major(2) + ...
        b * sin(theta_sub) * e_minor(2);

    % Highest axial point of the used ellipse arc.
    %
    % Ellipse:
    %   X(theta) = center + a*cos(theta)*e_major + b*sin(theta)*e_minor
    %
    % Only the z-components of the ellipse unit vectors contribute to:
    %   z(theta) = center_z + A_z*cos(theta) + B_z*sin(theta)
    %
    % The complete ellipse reaches its maximum z-value at theta_z_max.
    % This candidate is used only if it lies on the selected P3-to-P4 arc;
    % otherwise the highest endpoint of that arc is the sagitta.
    A_z = a * e_major(2);
    B_z = b * e_minor(2);
    theta_z_max = atan2(B_z, A_z);
    theta_z_max_from_theta3 = atan2( ...
        sin(theta_z_max - theta3), cos(theta_z_max - theta3));
    theta_tolerance = 1e-12;

    if delta_theta >= 0
        z_maximum_is_on_arc = theta_z_max_from_theta3 >= -theta_tolerance && ...
            theta_z_max_from_theta3 <= delta_theta + theta_tolerance;
    else
        z_maximum_is_on_arc = theta_z_max_from_theta3 <= theta_tolerance && ...
            theta_z_max_from_theta3 >= delta_theta - theta_tolerance;
    end

    if z_maximum_is_on_arc
        sub_sagitta_point = center + ...
            a * cos(theta_z_max) * e_major + ...
            b * sin(theta_z_max) * e_minor;
    elseif z3 >= z4
        sub_sagitta_point = P3;
    else
        sub_sagitta_point = P4;
    end

    % Ring-focus subreflector heights:
    %   P2:        sagitta-to-rim height from the highest point of the used
    %              ellipse arc to the outer rim P4.
    %   P_sag_tip: sagitta-to-tip height from the highest point to P3.
    %   P_tip:     rim-to-tip height between outer rim P4 and inner tip P3.
    sub_P = sub_sagitta_point(2) - z4;
    sub_sagitta_to_tip_height = sub_sagitta_point(2) - z3;
    sub_rim_to_tip_height = abs(z4 - z3);

    ellipse_error = max(abs(sqrt((x_sub - P5(1)).^2 + (z_sub - P5(2)).^2) + ...
        sqrt((x_sub - P6(1)).^2 + (z_sub - P6(2)).^2) - ellipse_length));
    endpoint_error = max(norm([x_sub(1), z_sub(1)] - P3), ...
        norm([x_sub(end), z_sub(end)] - P4));
    geometry_tolerance = 1e-8 * max([1, R, abs(z3), abs(z4)]);

    if ellipse_error > 1e-8 * max(1, ellipse_length)
        error('Numerical error in the ring-focus ellipse focal-distance sum.');
    end

    if endpoint_error > geometry_tolerance
        error('Numerical error while constructing the ring-focus ellipse.');
    end

    if min(x_sub) < -geometry_tolerance || max(x_sub) > r + geometry_tolerance
        error('The ring-focus ellipse lies outside 0 <= x <= r.');
    end

    % Directed angle from positive boresight at P6 to the outer
    % main-reflector rim P2.
    phi1 = atan2(Rm, z2 - z6) * 180 / pi;

    % Directed angle from positive boresight at feed P5 to the outer
    % main-reflector rim P2.
    feed_to_main_rim_half_angle = atan2(R, z2 - z5) * 180 / pi;

    % Angular region between the secondary rim and the main-reflector rim.
    spillover_angle = feed_to_main_rim_half_angle - v_deg;

    result = struct();
    result.system_type = 'ringfocus';
    result.secondary_kind = 'Ellipse';

    result.inputs = struct();
    result.inputs.D1 = D1;
    result.inputs.F1 = f1;
    result.inputs.f1_over_D1 = overall_f_over_D;
    result.inputs.D2 = D2;
    result.inputs.focus_distance = feed_to_main_distance;
    result.inputs.half_angle_deg = v_deg;
    result.inputs.input_mode = input_mode;

    result.parabola = struct();
    result.parabola.D1 = 2 * Rm;
    result.parabola.D1_half = Rm;
    result.parabola.F1 = f1;
    result.parabola.RoC1 = RoC1;
    result.parabola.P1 = main_P;
    result.parabola.E = 1;
    result.parabola.K = -1;

    result.secondary = struct();
    result.secondary.D2 = D2;
    result.secondary.D2_half = r;
    result.secondary.f2 = f2;
    result.secondary.RoC2 = RoC2;
    result.secondary.P2 = sub_P;
    result.secondary.sagitta_to_tip_height = sub_sagitta_to_tip_height;
    result.secondary.rim_to_tip_height = sub_rim_to_tip_height;
    result.secondary.P2x = NaN;
    result.secondary.E = E_geometry;
    result.secondary.K = K_geometry;
    result.secondary.E_magnification = E_geometry;
    result.secondary.K_magnification = K_geometry;
    result.secondary.a = a;
    result.secondary.b = b;
    result.secondary.c = c;
    result.secondary.two_a = 2 * a;
    result.secondary.two_c = 2 * c;
    secondary_axis = [e_major(1), 0, e_major(2)];
    secondary_axis = secondary_axis / norm(secondary_axis);
    result.secondary.axis_direction = secondary_axis;
    result.secondary.axis_angle_deg = acos(max(-1, min(1, ...
        secondary_axis(3)))) * 180 / pi;

    result.geometry = struct();
    result.geometry.primary_vertex_y = z1;
    result.geometry.primary_focus_y = z6;
    result.geometry.output_focus_y = z5;
    result.geometry.secondary_center_y = center(2);
    result.geometry.secondary_vertex_y = z3;
    result.geometry.secondary_edge_y = z4;
    result.geometry.R = R;
    result.geometry.r = r;
    result.geometry.Rm = Rm;
    result.geometry.zm = zm;
    result.geometry.P1 = P1;
    result.geometry.P2 = P2;
    result.geometry.P3 = P3;
    result.geometry.P4 = P4;
    result.geometry.P5 = P5;
    result.geometry.P6 = P6;
    result.geometry.sub_sagitta_point = sub_sagitta_point;
    result.geometry.sub_sagitta_theta = theta_z_max;
    result.geometry.sub_sagitta_is_interior = z_maximum_is_on_arc;
    result.geometry.x_main = x_main;
    result.geometry.z_main = z_main;
    result.geometry.x_sub = x_sub;
    result.geometry.z_sub = z_sub;
    result.geometry.ellipse_center = center;
    result.geometry.ellipse_e_major = e_major;
    result.geometry.ellipse_e_minor = e_minor;
    result.geometry.ellipse_theta_start = theta3;
    result.geometry.ellipse_theta_delta = delta_theta;

    result.antenna = struct();
    % These three derived Cassegrain/Gregorian quantities are intentionally
    % left undefined for the first ring-focus implementation.
    result.antenna.m = NaN;
    result.antenna.M = NaN;
    result.antenna.F = NaN;
    result.antenna.F_over_D1 = NaN;
    result.antenna.phi1 = phi1;
    result.antenna.phi2 = v_deg;
    result.antenna.feed_to_main_rim_half_angle = feed_to_main_rim_half_angle;
    result.antenna.spillover_angle = spillover_angle;
    result.antenna.D1 = D1;
    result.antenna.f1_over_D1 = overall_f_over_D;
    result.antenna.equivalent_parabola_D = 2 * Rm;
    result.antenna.equivalent_f_over_D = f1 / (2 * Rm);
    result.antenna.overall_f_over_D = overall_f_over_D;
    result.antenna.feed_to_sub_tip_distance = abs(z3 - z5);
    result.antenna.D2 = D2;
end

function value = get_input(inputs, field_name, default_value)
    if isstruct(inputs) && isfield(inputs, field_name) && ~isempty(inputs.(field_name))
        value = inputs.(field_name);
    else
        value = default_value;
    end
end

function value = get_logical_input(inputs, field_name, default_value)
    value = get_input(inputs, field_name, default_value);
    if ~isscalar(value) || ...
            ~(islogical(value) || (isnumeric(value) && isfinite(value)))
        error('%s must be a logical scalar.', field_name);
    end
    value = logical(value);
end

function result = attach_physics(result, frequency_hz)
    result.inputs.frequency_hz = frequency_hz;
    result.phys = gen_phys(frequency_hz);
end

function validate_positive(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || value <= 0
        error('%s must be a positive finite number.', name);
    end
end

function y = safe_sqrt(x)
    if x < 0 && x > -1e-10
        x = 0;
    end

    if x < 0
        error('Negative square-root argument: %.16g', x);
    end

    y = sqrt(x);
end

function rad = deg2rad_local(deg)
    rad = deg * pi / 180;
end
