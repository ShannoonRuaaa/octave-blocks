// SPDX-License-Identifier: GPL-3.0-or-later
// Octave Blocks: fixed-step scalar RK4 execution of a validated flat plan.
#include <octave/oct.h>
#include <octave/quit.h>
#include <cmath>
#include <limits>
#include <vector>

// Match the separate multiply and add operations in ob_runtime_integrate.
#if defined (__clang__)
#pragma clang fp contract(off)
#elif defined (__GNUC__)
#pragma GCC optimize ("fp-contract=off")
#endif

namespace
{
  using index_type = octave_idx_type;
  using Buffer = std::vector<double>;
  enum Op { op_constant = 1, op_integrator, op_gain, op_sum, op_scope, op_time_source, op_product };
  struct Instruction
  {
    Op code;
    index_type id, a, b;
    double arg;
  };

  NDArray vector_arg (const octave_value& value, const char *name)
  {
    if (! value.is_double_type () || value.iscomplex () || value.issparse ()
        || value.ndims () != 2
        || (value.rows () != 1 && value.columns () != 1
            && (value.rows () != 0 || value.columns () != 0)))
      error_with_id ("ob_native:InvalidPlan", "%s must be a dense real double vector", name);
    return value.array_value ();
  }

  index_type integer (double x, index_type lo, index_type hi, const char *name)
  {
    if (! std::isfinite (x) || x < lo || x > hi || x != std::floor (x))
      error_with_id ("ob_native:InvalidPlan", "Invalid integer in %s", name);
    return static_cast<index_type> (x);
  }
}

DEFUN_DLD (__ob_rk4_native__, args, nargout,
           "Internal scalar RK4 kernel (t, op, arg, a, b, order, selected [, stride]).")
{
  if ((args.length () != 7 && args.length () != 8) || nargout > 1)
    print_usage ();
  const NDArray t = vector_arg (args(0), "t");
  const NDArray op = vector_arg (args(1), "op");
  const NDArray arg = vector_arg (args(2), "arg");
  const NDArray a = vector_arg (args(3), "a");
  const NDArray b = vector_arg (args(4), "b");
  const NDArray order = vector_arg (args(5), "order");
  const NDArray selected = vector_arg (args(6), "selected");
  const index_type n = op.numel (), nt = t.numel ();
  if (! n || ! nt || arg.numel () != n || a.numel () != n || b.numel () != n
      || order.numel () != n)
    error_with_id ("ob_native:InvalidPlan", "Empty grid or inconsistent block counts");

  index_type stride = 1;
  if (args.length () == 8)
    {
      const NDArray step = vector_arg (args(7), "stride");
      if (step.numel () != 1 || ! std::isfinite (step(0)) || step(0) < 1
          || step(0) != std::floor (step(0)))
        error_with_id ("ob_native:InvalidPlan", "Stride must be a positive integer");
      stride = step(0) >= nt ? nt : static_cast<index_type> (step(0));
    }
  if (! std::isfinite (t(0)))
    error_with_id ("ob_native:InvalidTime", "Initial time must be finite");

  // Validate indices before any indirect access. Only state blocks can read
  // a later block, because their inputs are sampled after graph evaluation.
  std::vector<Instruction> program, states;
  std::vector<bool> ready (n, false);
  Buffer signals (n);
  for (index_type k = 0; k < n; ++k)
    {
      if (k % 4096 == 0) OCTAVE_QUIT;
      const index_type id = integer (order(k), 1, n, "order") - 1;
      const Op code = static_cast<Op> (integer (op(id), op_constant, op_product, "op"));
      const index_type left = integer (a(id), 0, n, "a") - 1;
      const index_type right = integer (b(id), 0, n, "b") - 1;
      const bool source = code == op_constant || code == op_time_source;
      if (ready[id] || ! std::isfinite (arg(id)) || source != (left < 0)
          || (code != op_sum && (code == op_product) != (right >= 0))
          || (left >= 0 && code != op_integrator && ! ready[left])
          || (right >= 0 && ! ready[right]))
        error_with_id ("ob_native:InvalidPlan", "Bad input, parameter or order at block %ld",
                       static_cast<long> (id + 1));
      ready[id] = true;
      const Instruction ins {code, id, left, right, arg(id)};
      if (code == op_constant || code == op_integrator)
        {
          signals[id] = ins.arg;
          if (code == op_integrator) states.push_back (ins);
        }
      else
        program.push_back (ins);
    }
  std::vector<index_type> channels;
  for (index_type i = 0; i < selected.numel (); ++i)
    channels.push_back (integer (selected(i), 1, n, "selected") - 1);
  const index_type rows = 1 + (nt - 1) / stride;
  if (selected.numel () > std::numeric_limits<index_type>::max () / rows)
    error_with_id ("ob_native:InvalidPlan", "Log dimensions exceed the index limit");
  Matrix output (rows, selected.numel ());

  // Signals for accepted times are reused for the first RK4 stage.
  auto evaluate = [&] (double now)
    {
      for (const auto& i : program)
        {
          switch (i.code)
            {
            case op_gain: signals[i.id] = i.arg * signals[i.a]; break;
            case op_sum: signals[i.id] = i.b < 0 ? signals[i.a] : signals[i.a] + signals[i.b]; break;
            case op_scope: signals[i.id] = signals[i.a]; break;
            case op_time_source: signals[i.id] = now; break;
            case op_product: signals[i.id] = signals[i.a] * signals[i.b]; break;
            default: break; // Constants and integrators are materialized separately.
            }
        }
    };
  const std::size_t ns = states.size ();
  Buffer base (ns), k1 (ns), k2 (ns), k3 (ns), k4 (ns);
  auto slopes = [&] (Buffer& k)
    {
      for (std::size_t j = 0; j < ns; ++j)
        {
          k[j] = signals[states[j].a];
          if (! std::isfinite (k[j]))
            error_with_id ("ob_native:InvalidDerivative", "Nonfinite derivative at block %ld",
                           static_cast<long> (states[j].id + 1));
        }
    };
  auto stage = [&] (const Buffer& previous, double scale, double now, Buffer& next)
    {
      for (std::size_t j = 0; j < ns; ++j)
        signals[states[j].id] = base[j] + scale * previous[j];
      evaluate (now);
      slopes (next);
    };
  for (index_type i = 0; i < nt; ++i)
    {
      if (i % 256 == 0) OCTAVE_QUIT;
      if (i)
        {
          const double h = t(i) - t(i-1);
          if (! std::isfinite (h) || h <= 0)
            error_with_id ("ob_native:InvalidTime", "Time gaps must be finite and positive");
          if (ns)
            {
              for (std::size_t j = 0; j < ns; ++j)
                base[j] = signals[states[j].id];
              const double half = h / 2, mid = t(i-1) + half;
              slopes (k1);
              stage (k1, half, mid, k2);
              stage (k2, half, mid, k3);
              stage (k3, h, t(i), k4);
              for (std::size_t j = 0; j < ns; ++j)
                signals[states[j].id] = base[j] + h / 6 * (k1[j] + 2*k2[j] + 2*k3[j] + k4[j]);
            }
        }
      evaluate (t(i));
      if (i % stride == 0)
        for (index_type j = 0; j < selected.numel (); ++j)
          output(i / stride, j) = signals[channels[j]];
    }
  return ovl (output);
}
