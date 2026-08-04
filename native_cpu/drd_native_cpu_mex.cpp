#include "mex.h"

#include <algorithm>
#include <complex>
#include <stdexcept>
#include <string>
#include <vector>

#include "drd_native_cpu_core.hpp"

namespace {

using drd_native_cpu::Complex;

void require_double_matrix(const mxArray* value, const char* name,
                           mwSize columns) {
    if (!mxIsDouble(value) || mxIsSparse(value) ||
        mxGetNumberOfDimensions(value) != 2 || mxGetN(value) != columns) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "%s must be a full double matrix with %u columns.",
            name, static_cast<unsigned>(columns));
    }
}

double scalar_double(const mxArray* value, const char* name) {
    if (!mxIsDouble(value) || mxIsComplex(value) ||
        mxGetNumberOfElements(value) != 1) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "%s must be a real double scalar.", name);
    }
    return mxGetScalar(value);
}

bool scalar_logical(const mxArray* value, const char* name) {
    if (mxIsLogicalScalar(value)) {
        return mxIsLogicalScalarTrue(value);
    }
    if (mxIsDouble(value) && !mxIsComplex(value) &&
        mxGetNumberOfElements(value) == 1) {
        const double numeric_value = mxGetScalar(value);
        if (numeric_value == 0.0 || numeric_value == 1.0) {
            return numeric_value != 0.0;
        }
    }
    mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
        "%s must be a logical scalar.", name);
    return false;
}

std::vector<Complex> read_complex(const mxArray* value, const char* name) {
    if (!mxIsDouble(value) || mxIsSparse(value)) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "%s must be a full double array.", name);
    }
    const std::size_t count = mxGetNumberOfElements(value);
    std::vector<Complex> result(count);
#if MX_HAS_INTERLEAVED_COMPLEX
    if (mxIsComplex(value)) {
        const mxComplexDouble* data = mxGetComplexDoubles(value);
        for (std::size_t index = 0; index < count; ++index) {
            result[index] = Complex(data[index].real, data[index].imag);
        }
    } else {
        const double* data = mxGetDoubles(value);
        for (std::size_t index = 0; index < count; ++index) {
            result[index] = Complex(data[index], 0.0);
        }
    }
#else
    const double* real_data = mxGetPr(value);
    const double* imaginary_data = mxGetPi(value);
    for (std::size_t index = 0; index < count; ++index) {
        result[index] = Complex(real_data[index],
            imaginary_data == nullptr ? 0.0 : imaginary_data[index]);
    }
#endif
    return result;
}

Complex scalar_complex(const mxArray* value, const char* name) {
    if (mxGetNumberOfElements(value) != 1) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "%s must be a double scalar.", name);
    }
    return read_complex(value, name)[0];
}

mxArray* complex_matrix(mwSize rows, mwSize columns,
                        const std::vector<Complex>& values) {
    mxArray* result = mxCreateDoubleMatrix(rows, columns, mxCOMPLEX);
#if MX_HAS_INTERLEAVED_COMPLEX
    mxComplexDouble* data = mxGetComplexDoubles(result);
    for (std::size_t index = 0; index < values.size(); ++index) {
        data[index].real = values[index].real();
        data[index].imag = values[index].imag();
    }
#else
    double* real_data = mxGetPr(result);
    double* imaginary_data = mxGetPi(result);
    for (std::size_t index = 0; index < values.size(); ++index) {
        real_data[index] = values[index].real();
        imaginary_data[index] = values[index].imag();
    }
#endif
    return result;
}

std::string command_string(const mxArray* value) {
    if (!mxIsChar(value)) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "The native CPU command must be text.");
    }
    char* raw = mxArrayToString(value);
    if (raw == nullptr) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "Could not read the native CPU command.");
    }
    std::string result(raw);
    mxFree(raw);
    return result;
}

void run_green(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    if (nrhs != 10 || nlhs > 2) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Usage",
            "[E,H] = drd_native_cpu_mex('green', obs, src, J, w, k, f, mu0, calculateE, threads)");
    }
    require_double_matrix(prhs[1], "observation points", 3);
    require_double_matrix(prhs[2], "source points", 3);
    require_double_matrix(prhs[3], "source current", 3);
    require_double_matrix(prhs[4], "integration weights", 1);
    const mwSize observation_count = mxGetM(prhs[1]);
    const mwSize source_count = mxGetM(prhs[2]);
    if (mxGetM(prhs[3]) != source_count || mxGetM(prhs[4]) != source_count) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "Source points, currents and weights must have equal row counts.");
    }
    const std::vector<Complex> current = read_complex(prhs[3], "source current");
    const bool calculate_electric = scalar_logical(prhs[8], "calculateE");
    const int threads = static_cast<int>(scalar_double(prhs[9], "threads"));
    std::vector<Complex> electric(calculate_electric ? observation_count * 3 : 0);
    std::vector<Complex> magnetic(observation_count * 3);
    drd_native_cpu::green_fields(mxGetDoubles(prhs[1]), observation_count,
        mxGetDoubles(prhs[2]), source_count, current.data(),
        mxGetDoubles(prhs[4]), scalar_double(prhs[5], "k"),
        scalar_double(prhs[6], "frequency"), scalar_double(prhs[7], "mu0"),
        calculate_electric, threads, electric.data(), magnetic.data());
    if (nlhs >= 1) {
        plhs[0] = calculate_electric
            ? complex_matrix(observation_count, 3, electric)
            : mxCreateDoubleMatrix(0, 0, mxREAL);
    }
    if (nlhs >= 2) {
        plhs[1] = complex_matrix(observation_count, 3, magnetic);
    }
}

void run_farfield(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    if (nrhs != 7 || nlhs > 1) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Usage",
            "E = drd_native_cpu_mex('farfield', directions, points, weightedJ, k, factor, threads)");
    }
    require_double_matrix(prhs[1], "directions", 3);
    require_double_matrix(prhs[2], "source points", 3);
    require_double_matrix(prhs[3], "weighted currents", 3);
    const mwSize direction_count = mxGetM(prhs[1]);
    const mwSize source_count = mxGetM(prhs[2]);
    if (mxGetM(prhs[3]) != source_count) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "Source points and weighted currents must have equal row counts.");
    }
    const std::vector<Complex> current = read_complex(prhs[3], "weighted currents");
    std::vector<Complex> electric(direction_count * 3);
    drd_native_cpu::far_field(mxGetDoubles(prhs[1]), direction_count,
        mxGetDoubles(prhs[2]), source_count, current.data(),
        scalar_double(prhs[4], "k"), scalar_complex(prhs[5], "factor"),
        static_cast<int>(scalar_double(prhs[6], "threads")), electric.data());
    if (nlhs >= 1) {
        plhs[0] = complex_matrix(direction_count, 3, electric);
    }
}

void run_ptd(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    if (nrhs != 17 || nlhs > 2) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Usage",
            "[E,H] = drd_native_cpu_mex('ptd', targets, sourceData, tm, te, k, eta, radius, floor, farMode, conjugateBranch, farSign, tePhiSign, teThetaSign, calculateE, calculateH, threads)");
    }
    require_double_matrix(prhs[1], "PTD targets", 3);
    require_double_matrix(prhs[2], "PTD source data", 19);
    require_double_matrix(prhs[3], "PTD TM strength", 1);
    require_double_matrix(prhs[4], "PTD TE strength", 1);
    const mwSize target_count = mxGetM(prhs[1]);
    const mwSize source_count = mxGetM(prhs[2]);
    if (mxGetM(prhs[3]) != source_count || mxGetM(prhs[4]) != source_count) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Input",
            "PTD source data and strengths must have equal row counts.");
    }
    const std::vector<Complex> tm = read_complex(prhs[3], "PTD TM strength");
    const std::vector<Complex> te = read_complex(prhs[4], "PTD TE strength");
    const bool calculate_electric = scalar_logical(prhs[14], "calculateE");
    const bool calculate_magnetic = scalar_logical(prhs[15], "calculateH");
    std::vector<Complex> electric(calculate_electric ? target_count * 3 : 0);
    std::vector<Complex> magnetic(calculate_magnetic ? target_count * 3 : 0);
    drd_native_cpu::ptd_fields(mxGetDoubles(prhs[1]), target_count,
        mxGetDoubles(prhs[2]), source_count, tm.data(), te.data(),
        scalar_double(prhs[5], "k"), scalar_double(prhs[6], "eta"),
        scalar_double(prhs[7], "observation radius"),
        scalar_double(prhs[8], "denominator floor"),
        scalar_logical(prhs[9], "far mode"),
        scalar_logical(prhs[10], "conjugate alpha branch"),
        static_cast<int>(scalar_double(prhs[11], "far phase sign")),
        static_cast<int>(scalar_double(prhs[12], "TE phi sign")),
        static_cast<int>(scalar_double(prhs[13], "TE theta sign")),
        calculate_electric, calculate_magnetic,
        static_cast<int>(scalar_double(prhs[16], "threads")),
        electric.data(), magnetic.data());
    if (nlhs >= 1) {
        plhs[0] = calculate_electric
            ? complex_matrix(target_count, 3, electric)
            : mxCreateDoubleMatrix(0, 0, mxREAL);
    }
    if (nlhs >= 2) {
        plhs[1] = calculate_magnetic
            ? complex_matrix(target_count, 3, magnetic)
            : mxCreateDoubleMatrix(0, 0, mxREAL);
    }
}

}  // namespace

void mexFunction(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    try {
        if (nrhs < 1) {
            mexErrMsgIdAndTxt("DRD:NativeCPU:Usage",
                "A native CPU command is required.");
        }
        const std::string command = command_string(prhs[0]);
        if (command == "green") {
            run_green(nlhs, plhs, nrhs, prhs);
        } else if (command == "farfield") {
            run_farfield(nlhs, plhs, nrhs, prhs);
        } else if (command == "ptd") {
            run_ptd(nlhs, plhs, nrhs, prhs);
        } else {
            mexErrMsgIdAndTxt("DRD:NativeCPU:Usage",
                "Unknown native CPU command: %s.", command.c_str());
        }
    } catch (const std::exception& error) {
        mexErrMsgIdAndTxt("DRD:NativeCPU:Runtime", "%s", error.what());
    }
}
