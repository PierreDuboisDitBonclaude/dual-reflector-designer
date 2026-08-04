function palette = DesignerTechnicalDrawingPalette()
%DESIGNERTECHNICALDRAWINGPALETTE Shared neo palette for drawing and keys.
%
% The neon colors echo the approved DRD icon on a cool light-gray
% technical-drawing background. Line styles provide a second visual code,
% so the drawing does not rely on color alone.

    palette.background = [0.890 0.902 0.918];  % #E3E6EA
    palette.frame = [0.357 0.392 0.439];       % #5B6470
    palette.text = [0.145 0.165 0.192];        % #252A31
    palette.title = palette.text;
    palette.construction = [0.478 0.518 0.565]; % #7A8490

    neon_red = [1.000 0.090 0.267];       % #FF1744
    neon_orange = [1.000 0.569 0.000];    % #FF9100
    neon_yellow = [1.000 0.918 0.000];    % #FFEA00
    neon_lime = [0.463 1.000 0.012];      % #76FF03
    neon_emerald = [0.000 0.902 0.463];   % #00E676
    dark_emerald = [0.000 0.608 0.302];   % #009B4D
    neon_cyan = [0.000 0.898 1.000];      % #00E5FF
    neon_blue = [0.161 0.475 1.000];      % #2979FF
    neon_violet = [0.835 0.000 0.976];    % #D500F9
    royal_violet = [0.486 0.227 0.929];   % #7C3AED

    palette.main = neon_blue;
    palette.main_light = neon_cyan;
    palette.secondary = neon_violet;
    palette.secondary_light = neon_red;
    palette.ray = neon_orange;
    palette.virtual_ray = neon_violet;
    palette.dimension = palette.text;
    palette.focus = dark_emerald;
    palette.feed = neon_blue;
    palette.coordinate = neon_red;
    palette.coordinate_axes = [0.035 0.039 0.047]; % graphite-black axes

    palette.angle_phi1 = neon_emerald;
    palette.angle_phi2 = neon_orange;
    palette.angle_phi3 = neon_violet;
    palette.angle_delta = palette.text;

    % Every dimension in the complete-system view receives a unique color.
    palette.dim_d1 = neon_blue;
    palette.dim_d2 = neon_violet;
    palette.dim_f1 = neon_cyan;
    palette.dim_2c = royal_violet;
    palette.dim_feed = neon_emerald;
    palette.dim_hole = neon_red;
    palette.dim_p1 = neon_orange;
    palette.dim_radial = neon_lime;
    palette.dim_a = neon_orange;
    palette.dim_b = neon_emerald;
    palette.dim_c = royal_violet;
    palette.dim_f2 = neon_blue;
    palette.dim_p2 = neon_lime;

    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        palette.font_scale = 1.15;
    else
        palette.font_scale = 1.0;
    end

    palette.line_width = 0.98;
    palette.profile_width = 1.30;
    palette.used_width = 1.70;
    palette.font_size = 9.8 * palette.font_scale;
    palette.small_font_size = 8.9 * palette.font_scale;
    palette.thin_width = 0.98;
    palette.helper_width = 1.15;
    palette.dimension_width = 0.95;
    palette.tick_width = 1.05;
end
