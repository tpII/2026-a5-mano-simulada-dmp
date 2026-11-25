#include "matematica.h"
#include <math.h>

float normalizarAngulo(float a) {
  while (a > PI) a -= 2.0f * PI;
  while (a < -PI) a += 2.0f * PI;
  return a;
}

void cuatDesdeEuler(float r, float p, float y, float q[4]) {
  float cr = cosf(r / 2), sr = sinf(r / 2);
  float cp = cosf(p / 2), sp = sinf(p / 2);
  float cy = cosf(y / 2), sy = sinf(y / 2);
  q[0] = cr * cp * cy + sr * sp * sy;
  q[1] = sr * cp * cy - cr * sp * sy;
  q[2] = cr * sp * cy + sr * cp * sy;
  q[3] = cr * cp * sy - sr * sp * cy;
}

void normalizarCuat(float q[4]) {
  float n = sqrtf(q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3]);
  if (n > 0.0f) {
    float inv = 1.0f / n;
    q[0] *= inv; q[1] *= inv; q[2] *= inv; q[3] *= inv;
  }
}