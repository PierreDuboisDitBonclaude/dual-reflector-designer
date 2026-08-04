#include <octave/oct.h>

#if defined(_WIN32)
#include <windows.h>
#else
#include <dlfcn.h>
#endif

#include <cstdint>
#include <string>

namespace {

using GreenFunction = int (*)(
    const double *,
    int,
    const double *,
    int,
    const double *,
    const double *,
    double,
    double *,
    double *);

using FarFieldFunction = int (*)(
    const double *,
    int,
    const double *,
    int,
    const double *,
    const double *,
    double,
    double,
    double,
    double *,
    double *);

using PtdFunction = int (*)(
    const double *,
    int,
    const double *,
    int,
    const double *,
    const double *,
    const double *,
    const double *,
    double,
    double,
    double,
    double,
    int,
    int,
    int,
    int,
    int,
    int,
    int,
    double *,
    double *,
    double *,
    double *);
using NufftFunction = int (*)(
    const double *,
    int64_t,
    const double *,
    const double *,
    const double *,
    int,
    double,
    double,
    double *,
    double *);

using LastErrorFunction = const char *(*)();

struct BridgeApi {
#if defined(_WIN32)
    HMODULE library = nullptr;
#else
    void *library = nullptr;
#endif
    GreenFunction green = nullptr;
    GreenFunction green_mixed = nullptr;
    FarFieldFunction farfield = nullptr;
    PtdFunction ptd = nullptr;
    NufftFunction nufft = nullptr;
    LastErrorFunction last_error = nullptr;
    std::string loaded_path;
};

BridgeApi bridge;

void unload_bridge()
{
    if (bridge.library == nullptr) {
        return;
    }
#if defined(_WIN32)
    FreeLibrary(bridge.library);
#else
    dlclose(bridge.library);
#endif
    bridge = BridgeApi();
}

void *load_symbol(const char *name)
{
#if defined(_WIN32)
    return reinterpret_cast<void *>(
        GetProcAddress(bridge.library, name));
#else
    return dlsym(bridge.library, name);
#endif
}

void load_bridge(const std::string &path)
{
    if (bridge.library != nullptr && bridge.loaded_path == path) {
        return;
    }
    unload_bridge();
#if defined(_WIN32)
    bridge.library = LoadLibraryA(path.c_str());
#else
    bridge.library = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
#endif
    if (bridge.library == nullptr) {
        error("Unable to load the native CUDA bridge: %s", path.c_str());
    }
    bridge.green = reinterpret_cast<GreenFunction>(
        load_symbol("po_green_cuda_f64"));
    bridge.green_mixed = reinterpret_cast<GreenFunction>(
        load_symbol("po_green_cuda_mixed_f64"));
    bridge.farfield = reinterpret_cast<FarFieldFunction>(
        load_symbol("po_farfield_cuda_f64"));
    bridge.ptd = reinterpret_cast<PtdFunction>(
        load_symbol("po_ptd_cuda_f64"));
    bridge.nufft = reinterpret_cast<NufftFunction>(
        load_symbol("po_nufft3d_type3_cuda_f64"));
    bridge.last_error = reinterpret_cast<LastErrorFunction>(
        load_symbol("po_cuda_last_error"));
    if (bridge.green == nullptr || bridge.green_mixed == nullptr ||
        bridge.farfield == nullptr ||
        bridge.ptd == nullptr ||
        bridge.nufft == nullptr ||
        bridge.last_error == nullptr) {
        unload_bridge();
        error("The native CUDA bridge has an incomplete export table.");
    }
    bridge.loaded_path = path;
}

Matrix require_real_matrix(
    const octave_value &value,
    octave_idx_type expected_columns,
    const char *name)
{
    if (!value.isnumeric() || value.iscomplex()) {
        error("%s must be a real Double matrix.", name);
    }
    Matrix matrix = value.matrix_value();
    if (matrix.columns() != expected_columns) {
        error("%s must have %d columns.", name, expected_columns);
    }
    return matrix;
}

ComplexMatrix require_complex_matrix(
    const octave_value &value,
    octave_idx_type expected_rows,
    octave_idx_type expected_columns,
    const char *name)
{
    if (!value.isnumeric()) {
        error("%s must be a numeric Double matrix.", name);
    }
    ComplexMatrix matrix = value.complex_matrix_value();
    if (matrix.rows() != expected_rows ||
        matrix.columns() != expected_columns) {
        error(
            "%s must have %d rows and %d columns.",
            name,
            expected_rows,
            expected_columns);
    }
    return matrix;
}

void split_complex_matrix(
    const ComplexMatrix &input,
    Matrix &real_part,
    Matrix &imaginary_part)
{
    real_part.resize(input.rows(), input.columns());
    imaginary_part.resize(input.rows(), input.columns());
    for (octave_idx_type index = 0; index < input.numel(); ++index) {
        const Complex value = input(index);
        real_part(index) = value.real();
        imaginary_part(index) = value.imag();
    }
}

ComplexMatrix join_complex_matrix(
    const Matrix &real_part,
    const Matrix &imaginary_part)
{
    ComplexMatrix output(real_part.rows(), real_part.columns());
    for (octave_idx_type index = 0;
            index < real_part.numel();
            ++index) {
        output(index) = Complex(real_part(index), imaginary_part(index));
    }
    return output;
}

std::string bridge_error_message()
{
    if (bridge.last_error == nullptr) {
        return "native CUDA bridge returned an unknown error";
    }
    const char *message = bridge.last_error();
    if (message == nullptr || message[0] == '\0') {
        return "native CUDA bridge returned an unknown error";
    }
    return std::string(message);
}

octave_value_list execute_green(const octave_value_list &args)
{
    if (args.length() != 6) {
        print_usage();
    }
    Matrix observations =
        require_real_matrix(args(2), 3, "observation_points");
    Matrix sources =
        require_real_matrix(args(3), 3, "source_points");
    ComplexMatrix currents = require_complex_matrix(
        args(4), sources.rows(), 3, "weighted_currents");
    const double wave_number = args(5).double_value();

    Matrix current_real;
    Matrix current_imaginary;
    split_complex_matrix(currents, current_real, current_imaginary);
    Matrix field_real(observations.rows(), 3);
    Matrix field_imaginary(observations.rows(), 3);

    const int status = bridge.green(
        observations.data(),
        static_cast<int>(observations.rows()),
        sources.data(),
        static_cast<int>(sources.rows()),
        current_real.data(),
        current_imaginary.data(),
        wave_number,
        field_real.rwdata(),
        field_imaginary.rwdata());
    if (status != 0) {
        error(
            "Octave CUDA Green failed (%d): %s",
            status,
            bridge_error_message().c_str());
    }

    octave_value_list output;
    output(0) = join_complex_matrix(field_real, field_imaginary);
    return output;
}

octave_value_list execute_green_mixed(const octave_value_list &args)
{
    if (args.length() != 6) {
        print_usage();
    }
    Matrix observations =
        require_real_matrix(args(2), 3, "observation_points");
    Matrix sources =
        require_real_matrix(args(3), 3, "source_points");
    ComplexMatrix currents = require_complex_matrix(
        args(4), sources.rows(), 3, "weighted_currents");
    const double wave_number = args(5).double_value();

    Matrix current_real;
    Matrix current_imaginary;
    split_complex_matrix(currents, current_real, current_imaginary);
    Matrix field_real(observations.rows(), 3);
    Matrix field_imaginary(observations.rows(), 3);

    const int status = bridge.green_mixed(
        observations.data(),
        static_cast<int>(observations.rows()),
        sources.data(),
        static_cast<int>(sources.rows()),
        current_real.data(),
        current_imaginary.data(),
        wave_number,
        field_real.rwdata(),
        field_imaginary.rwdata());
    if (status != 0) {
        error(
            "Octave mixed CUDA Green failed (%d): %s",
            status,
            bridge_error_message().c_str());
    }

    octave_value_list output;
    output(0) = join_complex_matrix(field_real, field_imaginary);
    return output;
}

octave_value_list execute_farfield(const octave_value_list &args)
{
    if (args.length() != 7) {
        print_usage();
    }
    Matrix directions =
        require_real_matrix(args(2), 3, "directions");
    Matrix sources =
        require_real_matrix(args(3), 3, "source_points");
    ComplexMatrix currents = require_complex_matrix(
        args(4), sources.rows(), 3, "weighted_currents");
    const double wave_number = args(5).double_value();
    const Complex common_factor = args(6).complex_value();

    Matrix current_real;
    Matrix current_imaginary;
    split_complex_matrix(currents, current_real, current_imaginary);
    Matrix field_real(directions.rows(), 3);
    Matrix field_imaginary(directions.rows(), 3);

    const int status = bridge.farfield(
        directions.data(),
        static_cast<int>(directions.rows()),
        sources.data(),
        static_cast<int>(sources.rows()),
        current_real.data(),
        current_imaginary.data(),
        wave_number,
        common_factor.real(),
        common_factor.imag(),
        field_real.rwdata(),
        field_imaginary.rwdata());
    if (status != 0) {
        error(
            "Octave CUDA far field failed (%d): %s",
            status,
            bridge_error_message().c_str());
    }

    octave_value_list output;
    output(0) = join_complex_matrix(field_real, field_imaginary);
    return output;
}

octave_value_list execute_nufft(const octave_value_list &args)
{
    if (args.length() != 7) {
        print_usage();
    }
    Matrix sources =
        require_real_matrix(args(2), 3, "source_points");
    ComplexMatrix currents = require_complex_matrix(
        args(3), sources.rows(), 3, "weighted_currents");
    Matrix targets =
        require_real_matrix(args(4), 3, "target_frequencies");
    const double tolerance = args(5).double_value();
    const double upsampling_factor = args(6).double_value();

    Matrix current_real;
    Matrix current_imaginary;
    split_complex_matrix(currents, current_real, current_imaginary);
    Matrix field_real(targets.rows(), 3);
    Matrix field_imaginary(targets.rows(), 3);

    const int status = bridge.nufft(
        sources.data(),
        static_cast<int64_t>(sources.rows()),
        current_real.data(),
        current_imaginary.data(),
        targets.data(),
        static_cast<int>(targets.rows()),
        tolerance,
        upsampling_factor,
        field_real.rwdata(),
        field_imaginary.rwdata());
    if (status != 0) {
        error(
            "Octave CUDA NUFFT failed (%d): %s",
            status,
            bridge_error_message().c_str());
    }

    octave_value_list output;
    output(0) = join_complex_matrix(field_real, field_imaginary);
    return output;
}

octave_value_list execute_ptd(const octave_value_list &args)
{
    if (args.length() != 16) {
        print_usage();
    }
    Matrix targets = require_real_matrix(args(2), 3, "targets");
    Matrix source_data =
        require_real_matrix(args(3), 19, "source_data");
    ComplexMatrix strengths = require_complex_matrix(
        args(4), source_data.rows(), 2, "strengths");
    const double wave_number = args(5).double_value();
    const double impedance = args(6).double_value();
    const double observation_radius = args(7).double_value();
    const double denominator_floor = args(8).double_value();
    const int far_mode = args(9).int_value();
    const int project_alpha_branch = args(10).int_value();
    const int far_source_phase_sign = args(11).int_value();
    const int te_phi_sign = args(12).int_value();
    const int te_theta_sign = args(13).int_value();
    const int calculate_electric = args(14).bool_value() ? 1 : 0;
    const int calculate_magnetic = args(15).bool_value() ? 1 : 0;

    Matrix strengths_real;
    Matrix strengths_imaginary;
    split_complex_matrix(
        strengths, strengths_real, strengths_imaginary);
    Matrix electric_real(targets.rows(), 3, 0.0);
    Matrix electric_imaginary(targets.rows(), 3, 0.0);
    Matrix magnetic_real(targets.rows(), 3, 0.0);
    Matrix magnetic_imaginary(targets.rows(), 3, 0.0);

    const int status = bridge.ptd(
        targets.data(),
        static_cast<int>(targets.rows()),
        source_data.data(),
        static_cast<int>(source_data.rows()),
        strengths_real.data(),
        strengths_imaginary.data(),
        strengths_real.data() + source_data.rows(),
        strengths_imaginary.data() + source_data.rows(),
        wave_number,
        impedance,
        observation_radius,
        denominator_floor,
        far_mode,
        project_alpha_branch,
        far_source_phase_sign,
        te_phi_sign,
        te_theta_sign,
        calculate_electric,
        calculate_magnetic,
        electric_real.rwdata(),
        electric_imaginary.rwdata(),
        magnetic_real.rwdata(),
        magnetic_imaginary.rwdata());
    if (status != 0) {
        error(
            "Octave CUDA PTD failed (%d): %s",
            status,
            bridge_error_message().c_str());
    }

    octave_value_list output;
    if (calculate_electric) {
        output(0) =
            join_complex_matrix(electric_real, electric_imaginary);
    } else {
        output(0) = ComplexMatrix(0, 3);
    }
    if (calculate_magnetic) {
        output(1) =
            join_complex_matrix(magnetic_real, magnetic_imaginary);
    } else {
        output(1) = ComplexMatrix(0, 3);
    }
    return output;
}
} // namespace

DEFUN_DLD(
    po_cuda_bridge_oct,
    args,
    ,
    "Native Double-Precision CUDA Green, far-field, PTD, and cuFINUFFT bridge.")
{
    if (args.length() < 2 ||
        !args(0).is_string() ||
        !args(1).is_string()) {
        print_usage();
    }

    const std::string operation = args(0).string_value();
    const std::string library_path = args(1).string_value();
    load_bridge(library_path);

    if (operation == "green") {
        return execute_green(args);
    }
    if (operation == "green_mixed") {
        return execute_green_mixed(args);
    }
    if (operation == "farfield") {
        return execute_farfield(args);
    }
    if (operation == "ptd") {
        return execute_ptd(args);
    }
    if (operation == "nufft3") {
        return execute_nufft(args);
    }
    error("Unknown native CUDA bridge operation: %s", operation.c_str());
    return octave_value_list();
}
