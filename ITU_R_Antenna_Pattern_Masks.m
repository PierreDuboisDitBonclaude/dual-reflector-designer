function masks = ITU_R_Antenna_Pattern_Masks(varargin)
%ITU_R_ANTENNA_PATTERN_MASKS Standalone ITU-R antenna-mask comparison.
%
%   ITU_R_Antenna_Pattern_Masks
%       uses the Dual Reflector Designer defaults D = 10 m and f = 2 GHz
%       and opens a standalone figure containing all implemented masks.
%
%   MASKS = ITU_R_Antenna_Pattern_Masks(...)
%       also returns the angles, mask values, validity limits and sources.
%
%   Optional name/value inputs:
%       'Diameter_m'          Main-reflector aperture diameter D [m]
%       'Frequency_Hz'       Frequency f [Hz]
%       'Efficiency'         Aperture efficiency eta for S.1844
%       'S1855PlaneAngle_deg' Plane angle theta for S.1855 [deg]
%       'PointCount'         Number of samples between 0 and 180 deg
%       'CreatePlot'         true or false
%       'FigureVisible'      'on' or 'off'
%       'PrintSummary'       true or false
%
%   Implemented recommendations:
%       ITU-R S.465-6  Co-polar FSS reference gain pattern
%       ITU-R S.580-6  GSO earth-station sidelobe design objective
%       ITU-R S.1844-0 Cross-polar VSAT reference gain pattern
%       ITU-R S.1855-0 Alternative GSO earth-station reference pattern
%       ITU-R S.524-9  Principal off-axis transmit e.i.r.p. density masks
%
%   Important:
%       S.465, S.580, S.1844 and S.1855 are gain patterns in dBi.
%       S.524 is an e.i.r.p. density limit and is therefore shown in
%       separate axes with its specified reference bandwidth.
%
%   The implementation is independently written from the equations in:
%       https://www.itu.int/rec/R-REC-S.465
%       https://www.itu.int/rec/R-REC-S.580
%       https://www.itu.int/rec/R-REC-S.1844
%       https://www.itu.int/rec/R-REC-S.1855
%       https://www.itu.int/rec/R-REC-S.524

    config = default_config();
    config = parse_options(config, varargin{:});
    validate_config(config);

    c0 = 299792458;
    lambda_m = c0 / config.Frequency_Hz;
    diameter_lambda = config.Diameter_m / lambda_m;
    phi_deg = linspace(0, 180, config.PointCount);

    [gain_s465, phi_min_s465] = mask_s465(phi_deg, diameter_lambda);
    [gain_s580, phi_min_s580, valid_s580] = ...
        mask_s580(phi_deg, diameter_lambda);
    [gain_s1844, limits_s1844, valid_s1844] = ...
        mask_s1844(phi_deg, diameter_lambda, config.Efficiency);
    [gain_s1855, phi_min_s1855, valid_s1855] = ...
        mask_s1855(phi_deg, diameter_lambda, ...
        config.S1855PlaneAngle_deg);

    eirp_s524_6_general = mask_s524_6_general(phi_deg);
    eirp_s524_6_new = mask_s524_6_new(phi_deg);
    eirp_s524_13_14 = mask_s524_13_14(phi_deg);
    eirp_s524_30 = mask_s524_30(phi_deg);

    masks = struct();
    masks.parameters = struct( ...
        'diameter_m', config.Diameter_m, ...
        'frequency_hz', config.Frequency_Hz, ...
        'wavelength_m', lambda_m, ...
        'diameter_lambda', diameter_lambda, ...
        'efficiency', config.Efficiency, ...
        's1855_plane_angle_deg', config.S1855PlaneAngle_deg);
    masks.phi_deg = phi_deg;

    masks.S465_6 = struct( ...
        'gain_dbi', gain_s465, ...
        'phi_min_deg', phi_min_s465, ...
        'valid', true, ...
        'quantity', 'Reference gain', ...
        'unit', 'dBi', ...
        'source', 'ITU-R S.465-6');
    masks.S580_6 = struct( ...
        'gain_dbi', gain_s580, ...
        'phi_min_deg', phi_min_s580, ...
        'valid', valid_s580, ...
        'quantity', 'Sidelobe design objective', ...
        'unit', 'dBi', ...
        'source', 'ITU-R S.580-6');
    masks.S1844_0 = struct( ...
        'gain_dbi', gain_s1844, ...
        'limits_deg', limits_s1844, ...
        'valid', valid_s1844, ...
        'quantity', 'Cross-polar reference gain', ...
        'unit', 'dBi', ...
        'source', 'ITU-R S.1844-0');
    masks.S1855_0 = struct( ...
        'gain_dbi', gain_s1855, ...
        'phi_min_deg', phi_min_s1855, ...
        'valid', valid_s1855, ...
        'quantity', 'Alternative reference gain', ...
        'unit', 'dBi', ...
        'source', 'ITU-R S.1855-0');
    masks.S524_9 = struct( ...
        'eirp_6GHz_general_dBW_per_4kHz', eirp_s524_6_general, ...
        'eirp_6GHz_new_dBW_per_4kHz', eirp_s524_6_new, ...
        'eirp_13_14GHz_dBW_per_40kHz', eirp_s524_13_14, ...
        'eirp_30GHz_dBW_per_40kHz', eirp_s524_30, ...
        'quantity', 'Maximum off-axis e.i.r.p. density', ...
        'source', 'ITU-R S.524-9');

    masks.sources = struct( ...
        'S465_6', 'https://www.itu.int/rec/R-REC-S.465', ...
        'S580_6', 'https://www.itu.int/rec/R-REC-S.580', ...
        'S1844_0', 'https://www.itu.int/rec/R-REC-S.1844', ...
        'S1855_0', 'https://www.itu.int/rec/R-REC-S.1855', ...
        'S524_9', 'https://www.itu.int/rec/R-REC-S.524');

    if config.PrintSummary
        print_summary(masks);
    end

    if config.CreatePlot
        plot_masks(masks, config.FigureVisible);
    end

    if nargout == 0
        clear masks;
    end
end

function config = default_config()
    config = struct();
    config.Diameter_m = 10;
    config.Frequency_Hz = 2e9;
    config.Efficiency = 0.65;
    config.S1855PlaneAngle_deg = 0;
    config.PointCount = 3601;
    config.CreatePlot = true;
    config.FigureVisible = 'on';
    config.PrintSummary = true;
end

function config = parse_options(config, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('ITU_R_Antenna_Pattern_Masks:NameValuePairs', ...
            'Optional inputs must be supplied as name/value pairs.');
    end

    field_names = fieldnames(config);
    for index = 1:2:numel(varargin)
        option_name = varargin{index};
        if ~ischar(option_name)
            error('ITU_R_Antenna_Pattern_Masks:OptionName', ...
                'Each option name must be a character vector.');
        end

        matched_field = '';
        for field_index = 1:numel(field_names)
            if strcmpi(option_name, field_names{field_index})
                matched_field = field_names{field_index};
                break;
            end
        end
        if isempty(matched_field)
            error('ITU_R_Antenna_Pattern_Masks:UnknownOption', ...
                'Unknown option "%s".', option_name);
        end
        config.(matched_field) = varargin{index + 1};
    end
end

function validate_config(config)
    validate_positive_scalar(config.Diameter_m, 'Diameter_m');
    validate_positive_scalar(config.Frequency_Hz, 'Frequency_Hz');
    validate_positive_scalar(config.PointCount, 'PointCount');

    if config.PointCount < 361 || config.PointCount ~= round(config.PointCount)
        error('ITU_R_Antenna_Pattern_Masks:PointCount', ...
            'PointCount must be an integer greater than or equal to 361.');
    end
    if ~isnumeric(config.Efficiency) || ~isscalar(config.Efficiency) || ...
            ~isfinite(config.Efficiency) || config.Efficiency <= 0 || ...
            config.Efficiency > 1
        error('ITU_R_Antenna_Pattern_Masks:Efficiency', ...
            'Efficiency must be a scalar in the interval (0, 1].');
    end
    if ~isnumeric(config.S1855PlaneAngle_deg) || ...
            ~isscalar(config.S1855PlaneAngle_deg) || ...
            ~isfinite(config.S1855PlaneAngle_deg)
        error('ITU_R_Antenna_Pattern_Masks:S1855PlaneAngle', ...
            'S1855PlaneAngle_deg must be a finite scalar.');
    end
    if ~(islogical(config.CreatePlot) || ...
            (isnumeric(config.CreatePlot) && isscalar(config.CreatePlot)))
        error('ITU_R_Antenna_Pattern_Masks:CreatePlot', ...
            'CreatePlot must be true or false.');
    end
    if ~(islogical(config.PrintSummary) || ...
            (isnumeric(config.PrintSummary) && isscalar(config.PrintSummary)))
        error('ITU_R_Antenna_Pattern_Masks:PrintSummary', ...
            'PrintSummary must be true or false.');
    end
    if ~ischar(config.FigureVisible) || ...
            ~(strcmpi(config.FigureVisible, 'on') || ...
            strcmpi(config.FigureVisible, 'off'))
        error('ITU_R_Antenna_Pattern_Masks:FigureVisible', ...
            'FigureVisible must be ''on'' or ''off''.');
    end
end

function validate_positive_scalar(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('ITU_R_Antenna_Pattern_Masks:PositiveScalar', ...
            '%s must be a positive finite scalar.', name);
    end
end

function [gain_dbi, phi_min_deg] = mask_s465(phi_deg, diameter_lambda)
    gain_dbi = nan(size(phi_deg));

    if diameter_lambda >= 50
        phi_min_deg = max(1, 100 / diameter_lambda);
    else
        phi_min_deg = max(2, 114 * diameter_lambda^(-1.09));
    end

    near_region = phi_deg >= phi_min_deg & phi_deg < 48;
    far_region = phi_deg >= 48 & phi_deg <= 180;
    gain_dbi(near_region) = 32 - 25 * log10(phi_deg(near_region));
    gain_dbi(far_region) = -10;
end

function [gain_dbi, phi_min_deg, valid] = ...
        mask_s580(phi_deg, diameter_lambda)
    gain_dbi = nan(size(phi_deg));
    phi_min_deg = max(1, 100 / diameter_lambda);
    valid = diameter_lambda >= 50;
    if ~valid
        return;
    end

    design_region = phi_deg >= phi_min_deg & phi_deg <= 20;
    bridge_region = phi_deg > 20 & phi_deg <= 26.3;
    s465_region = phi_deg > 26.3 & phi_deg < 48;
    back_region = phi_deg >= 48 & phi_deg <= 180;

    gain_dbi(design_region) = ...
        29 - 25 * log10(phi_deg(design_region));
    gain_dbi(bridge_region) = -3.5;
    gain_dbi(s465_region) = ...
        32 - 25 * log10(phi_deg(s465_region));
    gain_dbi(back_region) = -10;
end

function [gain_dbi, limits_deg, valid] = ...
        mask_s1844(phi_deg, diameter_lambda, efficiency)
    gain_dbi = nan(size(phi_deg));
    valid = diameter_lambda < 100;

    maximum_gain_dbi = ...
        10 * log10(efficiency * (pi * diameter_lambda)^2);
    phi_0p3_deg = 10.95 / diameter_lambda;
    phi_20_deg = 89.44 / diameter_lambda;
    phi_sxp_deg = 101 * diameter_lambda^(-0.99);
    limits_deg = struct( ...
        'phi_0p3', phi_0p3_deg, ...
        'phi_20', phi_20_deg, ...
        'phi_sxp', phi_sxp_deg, ...
        'maximum_gain_dbi', maximum_gain_dbi);

    if ~valid
        return;
    end

    region_1 = phi_deg >= 0 & phi_deg <= phi_0p3_deg;
    region_2 = phi_deg > phi_0p3_deg & phi_deg <= phi_20_deg;
    region_3 = phi_deg > phi_20_deg & phi_deg < phi_sxp_deg;
    region_4 = phi_deg >= phi_sxp_deg & phi_deg <= 7;
    region_5 = phi_deg > 7 & phi_deg <= 26.3;
    region_6 = phi_deg > 26.3 & phi_deg <= 48;
    region_7 = phi_deg > 48 & phi_deg <= 180;

    gain_dbi(region_1) = maximum_gain_dbi - 25;
    gain_dbi(region_2) = maximum_gain_dbi - 20;
    gain_dbi(region_3) = maximum_gain_dbi - ...
        0.0025 * (diameter_lambda * phi_deg(region_3)).^2;
    gain_dbi(region_4) = 23 - 20 * log10(phi_deg(region_4));
    gain_dbi(region_5) = 20.2 - 16.7 * log10(phi_deg(region_5));
    gain_dbi(region_6) = 32 - 25 * log10(phi_deg(region_6));
    gain_dbi(region_7) = -10;
end

function [gain_dbi, phi_min_deg, valid] = ...
        mask_s1855(phi_deg, diameter_lambda, plane_angle_deg)
    gain_dbi = nan(size(phi_deg));
    valid = diameter_lambda >= 15;
    phi_min_deg = max( ...
        15.85 * diameter_lambda^(-0.6), ...
        118 * diameter_lambda^(-1.06));
    if ~valid
        return;
    end

    plane_relaxation_dbi = ...
        3 * sin(plane_angle_deg * pi / 180)^2;
    region_1 = phi_deg >= phi_min_deg & phi_deg <= 7;
    region_2 = phi_deg > 7 & phi_deg <= 9.2;

    gain_dbi(region_1) = 29 + plane_relaxation_dbi - ...
        25 * log10(phi_deg(region_1));
    gain_dbi(region_2) = 7.9 + ...
        ((9.2 - phi_deg(region_2)) / 2.2) * ...
        plane_relaxation_dbi;

    if diameter_lambda >= 46.8
        region_3 = phi_deg > 9.2 & phi_deg <= 48;
        region_4 = phi_deg > 48 & phi_deg <= 180;
        gain_dbi(region_3) = ...
            32 - 25 * log10(phi_deg(region_3));
        gain_dbi(region_4) = -10;
    else
        region_3 = phi_deg > 9.2 & phi_deg <= 30.2;
        region_4 = phi_deg > 30.2 & phi_deg <= 70;
        region_5 = phi_deg > 70 & phi_deg <= 180;
        gain_dbi(region_3) = ...
            32 - 25 * log10(phi_deg(region_3));
        gain_dbi(region_4) = -5;
        gain_dbi(region_5) = 0;
    end
end

function eirp_density = mask_s524_6_general(phi_deg)
    eirp_density = nan(size(phi_deg));
    region_1 = phi_deg >= 2.5 & phi_deg < 48;
    region_2 = phi_deg >= 48 & phi_deg <= 180;
    eirp_density(region_1) = 35 - 25 * log10(phi_deg(region_1));
    eirp_density(region_2) = -7;
end

function eirp_density = mask_s524_6_new(phi_deg)
    eirp_density = nan(size(phi_deg));
    region_1 = phi_deg >= 2.5 & phi_deg <= 7;
    region_2 = phi_deg > 7 & phi_deg <= 9.2;
    region_3 = phi_deg > 9.2 & phi_deg <= 48;
    region_4 = phi_deg > 48 & phi_deg <= 180;
    eirp_density(region_1) = 32 - 25 * log10(phi_deg(region_1));
    eirp_density(region_2) = 11;
    eirp_density(region_3) = 35 - 25 * log10(phi_deg(region_3));
    eirp_density(region_4) = -7;
end

function eirp_density = mask_s524_13_14(phi_deg)
    eirp_density = nan(size(phi_deg));
    region_1 = phi_deg >= 2.5 & phi_deg <= 7;
    region_2 = phi_deg > 7 & phi_deg <= 9.2;
    region_3 = phi_deg > 9.2 & phi_deg <= 48;
    region_4 = phi_deg > 48 & phi_deg <= 180;
    eirp_density(region_1) = 39 - 25 * log10(phi_deg(region_1));
    eirp_density(region_2) = 18;
    eirp_density(region_3) = 42 - 25 * log10(phi_deg(region_3));
    eirp_density(region_4) = 0;
end

function eirp_density = mask_s524_30(phi_deg)
    eirp_density = nan(size(phi_deg));
    region_1 = phi_deg >= 2 & phi_deg <= 7;
    region_2 = phi_deg > 7 & phi_deg <= 9.2;
    region_3 = phi_deg > 9.2 & phi_deg <= 48;
    region_4 = phi_deg > 48 & phi_deg <= 180;
    eirp_density(region_1) = 19 - 25 * log10(phi_deg(region_1));
    eirp_density(region_2) = -2;
    eirp_density(region_3) = 22 - 25 * log10(phi_deg(region_3));
    eirp_density(region_4) = -10;
end

function plot_masks(masks, figure_visible)
    colors = [ ...
        0.05 0.35 0.70; ...
        0.85 0.25 0.15; ...
        0.10 0.60 0.35; ...
        0.65 0.20 0.65];
    phi_deg = masks.phi_deg;

    figure_handle = figure( ...
        'Name', 'ITU-R Antenna Pattern Masks', ...
        'NumberTitle', 'off', ...
        'Color', [1 1 1], ...
        'Visible', figure_visible);

    subplot(2, 2, 1);
    hold on;
    plot(phi_deg, masks.S465_6.gain_dbi, ...
        'Color', colors(1, :), 'LineWidth', 1.5);
    plot(phi_deg, masks.S580_6.gain_dbi, ...
        'Color', colors(2, :), 'LineWidth', 1.5);
    plot(phi_deg, masks.S1855_0.gain_dbi, ...
        'Color', colors(3, :), 'LineWidth', 1.5);
    hold off;
    format_axes('Off-axis angle phi [deg]', 'Reference gain [dBi]', ...
        'Co-polar reference patterns');
    legend({'ITU-R S.465-6', 'ITU-R S.580-6', ...
        'ITU-R S.1855-0'}, 'Location', 'northeast');
    xlim([0 180]);

    subplot(2, 2, 2);
    plot(phi_deg, masks.S1844_0.gain_dbi, ...
        'Color', colors(4, :), 'LineWidth', 1.5);
    format_axes('Off-axis angle phi [deg]', ...
        'Cross-polar reference gain [dBi]', ...
        'ITU-R S.1844-0, linearly polarized VSAT');
    legend({'ITU-R S.1844-0'}, 'Location', 'northeast');
    xlim([0 180]);

    subplot(2, 2, 3);
    hold on;
    plot(phi_deg, ...
        masks.S524_9.eirp_6GHz_general_dBW_per_4kHz, ...
        'Color', colors(1, :), 'LineWidth', 1.5);
    plot(phi_deg, ...
        masks.S524_9.eirp_6GHz_new_dBW_per_4kHz, ...
        'Color', colors(2, :), 'LineWidth', 1.5);
    hold off;
    format_axes('Off-axis angle phi [deg]', ...
        'Maximum e.i.r.p. [dB(W/4 kHz)]', ...
        'ITU-R S.524-9, 6 GHz');
    legend({'General emission', 'New antennas after 1988'}, ...
        'Location', 'northeast');
    xlim([0 180]);

    subplot(2, 2, 4);
    hold on;
    plot(phi_deg, ...
        masks.S524_9.eirp_13_14GHz_dBW_per_40kHz, ...
        'Color', colors(3, :), 'LineWidth', 1.5);
    plot(phi_deg, ...
        masks.S524_9.eirp_30GHz_dBW_per_40kHz, ...
        'Color', colors(4, :), 'LineWidth', 1.5);
    hold off;
    format_axes('Off-axis angle phi [deg]', ...
        'Maximum e.i.r.p. [dB(W/40 kHz)]', ...
        'ITU-R S.524-9, principal transmit masks');
    legend({'13/14 GHz', '30 GHz'}, 'Location', 'northeast');
    xlim([0 180]);

    set(figure_handle, 'Position', centered_figure_position());
end

function format_axes(x_label, y_label, title_text)
    grid on;
    box on;
    xlabel(x_label);
    ylabel(y_label);
    title(title_text);
    set(gca, 'FontName', 'Helvetica', 'FontSize', 9, ...
        'LineWidth', 0.8);
end

function position = centered_figure_position()
    screen_size = get(0, 'ScreenSize');
    width = min(1400, max(900, screen_size(3) * 0.78));
    height = min(850, max(620, screen_size(4) * 0.78));
    left = max(1, (screen_size(3) - width) / 2);
    bottom = max(1, (screen_size(4) - height) / 2);
    position = [left bottom width height];
end

function print_summary(masks)
    parameters = masks.parameters;
    fprintf('\nITU-R antenna-mask standalone comparison\n');
    fprintf('  Diameter D             : %.6g m\n', ...
        parameters.diameter_m);
    fprintf('  Frequency f            : %.6g GHz\n', ...
        parameters.frequency_hz / 1e9);
    fprintf('  Wavelength lambda      : %.6g m\n', ...
        parameters.wavelength_m);
    fprintf('  D/lambda               : %.6g\n', ...
        parameters.diameter_lambda);
    fprintf('  S.465-6 phi_min        : %.6g deg\n', ...
        masks.S465_6.phi_min_deg);
    fprintf('  S.580-6 phi_min        : %.6g deg\n', ...
        masks.S580_6.phi_min_deg);
    fprintf('  S.1855-0 phi_min       : %.6g deg\n', ...
        masks.S1855_0.phi_min_deg);
    fprintf('  S.1844-0 valid         : %s (requires D/lambda < 100)\n', ...
        yes_no(masks.S1844_0.valid));
    fprintf('  S.580-6 valid          : %s (primarily D/lambda >= 50)\n', ...
        yes_no(masks.S580_6.valid));
    fprintf('  S.1855-0 valid         : %s (requires D/lambda >= 15)\n', ...
        yes_no(masks.S1855_0.valid));
    fprintf(['  Note: S.524-9 curves are e.i.r.p. density limits, ', ...
        'not antenna gains.\n\n']);
end

function text_value = yes_no(logical_value)
    if logical_value
        text_value = 'yes';
    else
        text_value = 'no';
    end
end
