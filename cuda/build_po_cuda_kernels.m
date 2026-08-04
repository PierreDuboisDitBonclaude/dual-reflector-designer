function build_po_cuda_kernels()
%BUILD_PO_CUDA_KERNELS Compile the experimental CUDA kernels to PTX.

    cuda_dir = fileparts(mfilename('fullpath'));
    build_dir = fullfile(cuda_dir, 'build');
    if ~exist(build_dir, 'dir')
        mkdir(build_dir);
    end

    original_dir = pwd;
    cleanup = onCleanup(@() cd(original_dir));
    cd(build_dir);
    source_files = { ...
        fullfile(cuda_dir, 'po_farfield_kernels.cu'), ...
        fullfile(cuda_dir, 'po_green_kernels.cu'), ...
        fullfile(cuda_dir, 'ptd_shore_yaghjian_kernels.cu')};
    for source_index = 1:numel(source_files)
        source_file = source_files{source_index};
        [~, source_name] = fileparts(source_file);
        output_file = fullfile(build_dir, [source_name, '.ptx']);
        fprintf('Compiling %s with MATLAB mexcuda.\n', source_name);
        mexcuda('-ptx', '-R2018a', source_file);
        if ~exist(output_file, 'file')
            error('CUDA PTX compilation did not create %s.', output_file);
        end
        fprintf('Created %s\n', output_file);
    end
end
