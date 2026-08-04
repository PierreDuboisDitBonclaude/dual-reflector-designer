#include <octave/oct.h>

#include <complex>
#include <stdexcept>
#include <string>
#include <vector>

#include "drd_finufft_runtime.hpp"
#include "drd_native_cpu_core.hpp"

namespace {

using drd_native_cpu::Complex;

Matrix real_matrix(const octave_value& value, const char* name,
                   octave_idx_type columns) {
    Matrix result = value.matrix_value();
    if (result.columns() != columns) {
        error("%s must have %lld columns.", name,
            static_cast<long long>(columns));
    }
    return result;
}

std::vector<Complex> complex_values(const octave_value& value) {
    ComplexMatrix matrix = value.complex_matrix_value();
    const Complex* input = matrix.fortran_vec();
    return std::vector<Complex>(input, input + matrix.numel());
}

ComplexMatrix output_matrix(octave_idx_type rows, octave_idx_type columns,
                            const std::vector<Complex>& values) {
    ComplexMatrix result(rows, columns);
    std::copy(values.begin(), values.end(), result.fortran_vec());
    return result;
}

octave_value_list run_green(const octave_value_list& args, int nargout) {
    if (args.length() != 10 || nargout > 2) {
        print_usage();
    }
    Matrix observations = real_matrix(args(1), "observation points", 3);
    Matrix sources = real_matrix(args(2), "source points", 3);
    ComplexMatrix current_matrix = args(3).complex_matrix_value();
    Matrix weights = real_matrix(args(4), "integration weights", 1);
    if (current_matrix.columns() != 3 ||
        current_matrix.rows() != sources.rows() ||
        weights.rows() != sources.rows()) {
        error("Source points, currents and weights must have matching rows.");
    }
    std::vector<Complex> currents(
        current_matrix.fortran_vec(),
        current_matrix.fortran_vec() + current_matrix.numel());
    const bool calculate_electric = args(8).bool_value();
    std::vector<Complex> electric(calculate_electric
        ? static_cast<std::size_t>(observations.rows()) * 3 : 0);
    std::vector<Complex> magnetic(
        static_cast<std::size_t>(observations.rows()) * 3);
    drd_native_cpu::green_fields(observations.fortran_vec(), observations.rows(),
        sources.fortran_vec(), sources.rows(), currents.data(),
        weights.fortran_vec(), args(5).double_value(), args(6).double_value(),
        args(7).double_value(), calculate_electric,
        args(9).int_value(), electric.data(), magnetic.data());
    octave_value_list result;
    if (nargout >= 1) {
        result(0) = calculate_electric
            ? octave_value(output_matrix(observations.rows(), 3, electric))
            : octave_value(Matrix());
    }
    if (nargout >= 2) {
        result(1) = output_matrix(observations.rows(), 3, magnetic);
    }
    return result;
}

octave_value_list run_farfield(const octave_value_list& args, int nargout) {
    if (args.length() != 7 || nargout > 1) {
        print_usage();
    }
    Matrix directions = real_matrix(args(1), "directions", 3);
    Matrix sources = real_matrix(args(2), "source points", 3);
    ComplexMatrix current_matrix = args(3).complex_matrix_value();
    if (current_matrix.columns() != 3 ||
        current_matrix.rows() != sources.rows()) {
        error("Source points and weighted currents must have matching rows.");
    }
    std::vector<Complex> currents(
        current_matrix.fortran_vec(),
        current_matrix.fortran_vec() + current_matrix.numel());
    const Complex factor = args(5).complex_value();
    std::vector<Complex> electric(
        static_cast<std::size_t>(directions.rows()) * 3);
    drd_native_cpu::far_field(directions.fortran_vec(), directions.rows(),
        sources.fortran_vec(), sources.rows(), currents.data(),
        args(4).double_value(), factor, args(6).int_value(), electric.data());
    octave_value_list result;
    if (nargout >= 1) {
        result(0) = output_matrix(directions.rows(), 3, electric);
    }
    return result;
}

octave_value_list run_nufft3(const octave_value_list& args, int nargout) {
    if (args.length() != 8 || nargout > 1) {
        print_usage();
    }
    Matrix sources = real_matrix(args(1), "source points", 3);
    ComplexMatrix current_matrix = args(2).complex_matrix_value();
    Matrix targets = real_matrix(args(3), "target frequencies", 3);
    if (current_matrix.columns() != 3 ||
        current_matrix.rows() != sources.rows()) {
        error("Source points and weighted currents must have matching rows.");
    }
    const double tolerance = args(4).double_value();
    const double upsampling = args(5).double_value();
    const int thread_count = args(6).int_value();
    if (!(tolerance > 0.0 && tolerance < 1.0) ||
        !(upsampling == 1.25 || upsampling == 2.0) || thread_count < 1) {
        error("Invalid FINUFFT tolerance, upsampling factor or thread count.");
    }

    drd_finufft_runtime::Library library(args(7).string_value());
    finufft_opts options;
    library.default_options(&options);
    options.nthreads = thread_count;
    options.upsampfac = upsampling;
    options.maxbatchsize = 1;
    options.debug = 0;
    options.showwarn = 0;

    const std::int64_t modes[3] = {1, 1, 1};
    drd_finufft_runtime::PlanGuard plan(library.destroy);
    drd_finufft_runtime::check_status(
        library.make_plan(3, 3, modes, 1, 1, tolerance,
                          plan.address(), &options),
        "makeplan");
    const double* source_data = sources.fortran_vec();
    const double* target_data = targets.fortran_vec();
    drd_finufft_runtime::check_status(
        library.set_points(
            plan.get(), static_cast<std::int64_t>(sources.rows()),
            source_data, source_data + sources.rows(),
            source_data + 2 * sources.rows(),
            static_cast<std::int64_t>(targets.rows()),
            target_data, target_data + targets.rows(),
            target_data + 2 * targets.rows()),
        "setpts");

    ComplexMatrix result(targets.rows(), 3);
    Complex* weights = current_matrix.fortran_vec();
    Complex* output = result.fortran_vec();
    for (octave_idx_type component = 0; component < 3; ++component) {
        drd_finufft_runtime::check_status(
            library.execute(
                plan.get(),
                static_cast<void*>(weights + component * sources.rows()),
                static_cast<void*>(output + component * targets.rows())),
            "execute");
    }

    octave_value_list values;
    if (nargout >= 1) {
        values(0) = result;
    }
    return values;
}

octave_value_list run_ptd(const octave_value_list& args, int nargout) {
    if (args.length() != 17 || nargout > 2) {
        print_usage();
    }
    Matrix targets = real_matrix(args(1), "PTD targets", 3);
    Matrix source_data = real_matrix(args(2), "PTD source data", 19);
    ComplexMatrix tm_matrix = args(3).complex_matrix_value();
    ComplexMatrix te_matrix = args(4).complex_matrix_value();
    if (tm_matrix.columns() != 1 || te_matrix.columns() != 1 ||
        tm_matrix.rows() != source_data.rows() ||
        te_matrix.rows() != source_data.rows()) {
        error("PTD source data and strengths must have matching rows.");
    }
    std::vector<Complex> tm(tm_matrix.fortran_vec(),
        tm_matrix.fortran_vec() + tm_matrix.numel());
    std::vector<Complex> te(te_matrix.fortran_vec(),
        te_matrix.fortran_vec() + te_matrix.numel());
    const bool calculate_electric = args(14).bool_value();
    const bool calculate_magnetic = args(15).bool_value();
    std::vector<Complex> electric(calculate_electric
        ? static_cast<std::size_t>(targets.rows()) * 3 : 0);
    std::vector<Complex> magnetic(calculate_magnetic
        ? static_cast<std::size_t>(targets.rows()) * 3 : 0);
    drd_native_cpu::ptd_fields(targets.fortran_vec(), targets.rows(),
        source_data.fortran_vec(), source_data.rows(), tm.data(), te.data(),
        args(5).double_value(), args(6).double_value(),
        args(7).double_value(), args(8).double_value(),
        args(9).bool_value(), args(10).bool_value(),
        args(11).int_value(), args(12).int_value(), args(13).int_value(),
        calculate_electric, calculate_magnetic, args(16).int_value(),
        electric.data(), magnetic.data());
    octave_value_list result;
    if (nargout >= 1) {
        result(0) = calculate_electric
            ? octave_value(output_matrix(targets.rows(), 3, electric))
            : octave_value(Matrix());
    }
    if (nargout >= 2) {
        result(1) = calculate_magnetic
            ? octave_value(output_matrix(targets.rows(), 3, magnetic))
            : octave_value(Matrix());
    }
    return result;
}

}  // namespace

DEFUN_DLD(drd_native_cpu_oct, args, nargout,
          "Native Double CPU kernels for Dual Reflector Designer.") {
    try {
        if (args.length() < 1) {
            print_usage();
        }
        const std::string command = args(0).string_value();
        if (command == "green") {
            return run_green(args, nargout);
        }
        if (command == "farfield") {
            return run_farfield(args, nargout);
        }
        if (command == "nufft3") {
            return run_nufft3(args, nargout);
        }
        if (command == "ptd") {
            return run_ptd(args, nargout);
        }
        error("Unknown native CPU command: %s.", command.c_str());
    } catch (const std::exception& exception) {
        error("Native CPU error: %s", exception.what());
    }
    return octave_value_list();
}
