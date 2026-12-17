/* The four level-1 BLAS routines that liblinear's tron.cpp calls.
 * Debian's liblinear source has its bundled BLAS removed ("Get-rid-of-BLAS.patch") and links the system libblas,
 * which would need a Fortran or OpenBLAS cross build. These plain C versions replace it for the router build.
 * Written for this project (2026-12-17); Fortran calling convention (all arguments by pointer, trailing underscore). */
#include <math.h>

double ddot_(int *n, double *x, int *incx, double *y, int *incy)
{
    double s = 0.0;
    int i, ix = (*incx < 0) ? (1 - *n) * *incx : 0, iy = (*incy < 0) ? (1 - *n) * *incy : 0;
    for (i = 0; i < *n; i++, ix += *incx, iy += *incy)
        s += x[ix] * y[iy];
    return s;
}

int daxpy_(int *n, double *a, double *x, int *incx, double *y, int *incy)
{
    int i, ix = (*incx < 0) ? (1 - *n) * *incx : 0, iy = (*incy < 0) ? (1 - *n) * *incy : 0;
    if (*a == 0.0)
        return 0;
    for (i = 0; i < *n; i++, ix += *incx, iy += *incy)
        y[iy] += *a * x[ix];
    return 0;
}

int dscal_(int *n, double *a, double *x, int *incx)
{
    int i, ix = 0;
    if (*incx <= 0)
        return 0;
    for (i = 0; i < *n; i++, ix += *incx)
        x[ix] *= *a;
    return 0;
}

/* Euclidean norm, scaled by the largest element so that the squares cannot overflow. */
double dnrm2_(int *n, double *x, int *incx)
{
    double big = 0.0, s = 0.0, t;
    int i, ix = 0;
    if (*n < 1 || *incx < 1)
        return 0.0;
    for (i = 0; i < *n; i++, ix += *incx)
        if (fabs(x[ix]) > big)
            big = fabs(x[ix]);
    if (big == 0.0)
        return 0.0;
    for (i = 0, ix = 0; i < *n; i++, ix += *incx) {
        t = x[ix] / big;
        s += t * t;
    }
    return big * sqrt(s);
}
