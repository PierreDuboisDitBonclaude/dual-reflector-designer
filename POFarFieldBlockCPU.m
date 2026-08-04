function E_block = POFarFieldBlockCPU(direction_block, patch_points, ...
        weighted_currents, k, common_factor)
%POFARFIELDBLOCKCPU Evaluate one complete-patch far-field block on the CPU.

    phase_matrix = exp(1j * k .* (direction_block * patch_points.'));
    current_sum = phase_matrix * weighted_currents;
    radial_current = sum(direction_block .* current_sum, 2);
    transverse_current = current_sum - ...
        bsxfun(@times, radial_current, direction_block);
    E_block = common_factor .* transverse_current;
end
