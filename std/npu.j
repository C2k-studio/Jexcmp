// npu 0.3.0 -- the NPU of the phone through NNAPI: layers with FIXED weights: NpuLinear, NpuConv2d, and a whole network as one model (NpuNet).   #import <npu>   (a program that uses it is built like one that uses <native>)
//   if Npu::available() {
//       NpuLinear l = NpuLinear::make(w, bias, 64, 256, 256);   // w: 256 x 256 numbers (row i = the weights of output i), bias: 256 numbers or null; 64 rows of x at a time
//       l.run(x, y);                                            // x: 64 x 256, y: 64 x 256 (float32 in, float32 out)
//       l.destroy();
//   }
// What was measured on a Kirin 990 (docs/design/26): one product of 512 x 512 x 512 in 8.8 ms (our NEON CPU 37 ms, the GPU 15 ms), 256 in 4.6 ms (CPU 5.5, GPU 3.6),
// 128 in 3.2 ms (CPU 1.0; a call costs about 3 ms, so for one row at a time (m = 1) the CPU wins; from 8 rows the NPU is level or faster). Making the model for a weight matrix takes about 70 ms (measured with 256 x 256 and 512 x 512), so use it for inference
// (the weights stay) and not for training (the weights change at every step). The NPU computes in half precision: numbers above 65504 overflow and the digits are about 3.
// The weights must be constants of the model: NNAPI on this phone refuses a model whose weights are an input (error 4). Biggest size tried: 512; 1024 was too slow.
// Without NNAPI or without an NPU device `available()` is false and `make` gives a layer with ok = false: the program goes on with the CPU.
#import <native>

i64 npu_lib;
i64 npu_dev;                  // the NNAPI device that is the NPU (the first one that is not the reference CPU), or 0
i64 npu_tried;
i64 npu_f_model_create;
i64 npu_f_add_operand;
i64 npu_f_set_value;
i64 npu_f_add_operation;
i64 npu_f_identify;
i64 npu_f_relax;
i64 npu_f_finish;
i64 npu_f_comp_create;
i64 npu_f_comp_finish;
i64 npu_f_exec_create;
i64 npu_f_exec_input;
i64 npu_f_exec_output;
i64 npu_f_exec_compute;
i64 npu_f_model_free;
i64 npu_f_comp_free;
i64 npu_f_exec_free;

// find NNAPI and the NPU device once
void npu_init() {
    if npu_tried == 1 { return; }
    npu_tried = 1;
    npu_lib = Native::open("libneuralnetworks.so");
    if npu_lib == 0 { return; }
    i64 cnt = (i64)Mem::alloc(16);
    Native::poke32(cnt, 0);
    i64 f = Native::sym(npu_lib, "ANeuralNetworks_getDeviceCount");
    if f == 0 || Native::call1(f, cnt) != 0 { npu_lib = 0; return; }
    i64 getd = Native::sym(npu_lib, "ANeuralNetworks_getDevice");
    i64 nameof = Native::sym(npu_lib, "ANeuralNetworksDevice_getName");
    i64 pdev = (i64)Mem::alloc(16);
    i64 pname = (i64)Mem::alloc(16);
    i64 found = 0;
    for i in 0..Native::peek32(cnt) {
        Native::poke64(pdev, 0);
        Native::call2(getd, i, pdev);
        Native::poke64(pname, 0);
        Native::call2(nameof, Native::peek64(pdev), pname);
        String nm = Native::text(Native::peek64(pname));
        if found == 0 && !(nm == "nnapi-reference") { found = Native::peek64(pdev); }
    }
    npu_dev = found;
    npu_f_model_create = Native::sym(npu_lib, "ANeuralNetworksModel_create");
    npu_f_add_operand = Native::sym(npu_lib, "ANeuralNetworksModel_addOperand");
    npu_f_set_value = Native::sym(npu_lib, "ANeuralNetworksModel_setOperandValue");
    npu_f_add_operation = Native::sym(npu_lib, "ANeuralNetworksModel_addOperation");
    npu_f_identify = Native::sym(npu_lib, "ANeuralNetworksModel_identifyInputsAndOutputs");
    npu_f_relax = Native::sym(npu_lib, "ANeuralNetworksModel_relaxComputationFloat32toFloat16");
    npu_f_finish = Native::sym(npu_lib, "ANeuralNetworksModel_finish");
    npu_f_comp_create = Native::sym(npu_lib, "ANeuralNetworksCompilation_createForDevices");
    npu_f_comp_finish = Native::sym(npu_lib, "ANeuralNetworksCompilation_finish");
    npu_f_exec_create = Native::sym(npu_lib, "ANeuralNetworksExecution_create");
    npu_f_exec_input = Native::sym(npu_lib, "ANeuralNetworksExecution_setInput");
    npu_f_exec_output = Native::sym(npu_lib, "ANeuralNetworksExecution_setOutput");
    npu_f_exec_compute = Native::sym(npu_lib, "ANeuralNetworksExecution_compute");
    npu_f_model_free = Native::sym(npu_lib, "ANeuralNetworksModel_free");
    npu_f_comp_free = Native::sym(npu_lib, "ANeuralNetworksCompilation_free");
    npu_f_exec_free = Native::sym(npu_lib, "ANeuralNetworksExecution_free");
    if npu_f_comp_create == 0 || npu_f_exec_compute == 0 || npu_f_relax == 0 { npu_dev = 0; }
}

// the type of an operand: type 3 is a tensor of float32, 1 a number of 32 bits (a scalar has no dimensions)
i64 npu_type(i64 type, i64 d0, i64 d1) {
    i64 t = (i64)Mem::alloc(48);
    for i in 0..6 { Native::poke64(t + i * 8, 0); }
    Native::poke32(t, type);
    i64 nd = 0;
    if d0 > 0 { nd = 1; }
    if d1 > 0 { nd = 2; }
    Native::poke32(t + 4, nd);
    i64 dims = t + 32;
    Native::poke32(dims, d0);
    Native::poke32(dims + 4, d1);
    if nd > 0 { Native::poke64(t + 8, dims); }                  // a scalar has no dimensions: the pointer must be null
    return t;
}

struct NpuLinear {
    bool ok;
    i64 code;                 // 0 when it worked, else the NNAPI error of the step that failed (or -1: no NPU)
    i64 model;
    i64 comp;
    i64 m;
    i64 k;
    i64 n;

    // w: n x k numbers (row-major), bias: n numbers or null; x has m rows
    static NpuLinear make(float^ w, float^ bias, i64 m, i64 k, i64 n) {
        NpuLinear l;
        l.ok = false;
        l.code = -1;
        l.m = m; l.k = k; l.n = n;
        npu_init();
        if npu_dev == 0 { return l; }
        i64 pm = (i64)Mem::alloc(16);
        Native::poke64(pm, 0);
        i64 rc = Native::call1(npu_f_model_create, pm);
        if rc != 0 { l.code = rc; return l; }
        i64 model = Native::peek64(pm);
        l.model = model;
        rc = Native::call2(npu_f_add_operand, model, npu_type(3, m, k));            // 0 the input x
        rc = rc + Native::call2(npu_f_add_operand, model, npu_type(3, n, k));       // 1 the weights
        rc = rc + Native::call2(npu_f_add_operand, model, npu_type(3, n, 0));       // 2 the bias
        rc = rc + Native::call2(npu_f_add_operand, model, npu_type(1, 0, 0));      // 3 the activation (none)
        rc = rc + Native::call2(npu_f_add_operand, model, npu_type(3, m, n));       // 4 the output
        float^ b0 = bias;
        if bias == null {
            b0 = (float^)Mem::alloc(n * 4 + 16);
            for i in 0..n { b0[i] = 0.0; }
        }
        i64 act = (i64)Mem::alloc(16);
        Native::poke32(act, 0);
        rc = rc + Native::call4(npu_f_set_value, model, 1, (i64)w, n * k * 4);
        rc = rc + Native::call4(npu_f_set_value, model, 2, (i64)b0, n * 4);
        rc = rc + Native::call4(npu_f_set_value, model, 3, act, 4);
        i64 ins = (i64)Mem::alloc(32);
        Native::poke32(ins, 0); Native::poke32(ins + 4, 1); Native::poke32(ins + 8, 2); Native::poke32(ins + 12, 3);
        i64 outs = (i64)Mem::alloc(16);
        Native::poke32(outs, 4);
        rc = rc + Native::call6(npu_f_add_operation, model, 9, 4, ins, 1, outs);        // 9: FULLY_CONNECTED
        i64 in0 = (i64)Mem::alloc(16);
        Native::poke32(in0, 0);
        rc = rc + Native::call5(npu_f_identify, model, 1, in0, 1, outs);
        rc = rc + Native::call2(npu_f_relax, model, 1);
        rc = rc + Native::call1(npu_f_finish, model);
        if rc != 0 { l.code = rc; return l; }
        i64 devs = (i64)Mem::alloc(16);
        Native::poke64(devs, npu_dev);
        i64 pc = (i64)Mem::alloc(16);
        Native::poke64(pc, 0);
        rc = Native::call4(npu_f_comp_create, model, devs, 1, pc);
        if rc != 0 { l.code = rc; return l; }
        l.comp = Native::peek64(pc);
        rc = Native::call1(npu_f_comp_finish, l.comp);
        if rc != 0 { l.code = rc; return l; }
        l.code = 0;
        l.ok = true;
        return l;
    }

    // y (m x n) = x (m x k) * W^T + bias; false when the NPU says no
    bool run(self, float^ x, float^ y) {
        if !self.ok { return false; }
        i64 pe = (i64)Mem::alloc(16);
        Native::poke64(pe, 0);
        if Native::call2(npu_f_exec_create, self.comp, pe) != 0 { return false; }
        i64 ex = Native::peek64(pe);
        i64 rc = Native::call5(npu_f_exec_input, ex, 0, 0, (i64)x, self.m * self.k * 4);
        rc = rc + Native::call5(npu_f_exec_output, ex, 0, 0, (i64)y, self.m * self.n * 4);
        if rc == 0 { rc = Native::call1(npu_f_exec_compute, ex); }
        if npu_f_exec_free != 0 { Native::call1(npu_f_exec_free, ex); }
        return rc == 0;
    }

    void destroy(self) {
        if self.ok {
            if npu_f_comp_free != 0 { Native::call1(npu_f_comp_free, self.comp); }
            if npu_f_model_free != 0 { Native::call1(npu_f_model_free, self.model); }
            self.ok = false;
        }
    }
}

// the type of a tensor of float32 with four dimensions, written into t (48 bytes of the caller)
void npu_type4(i64 t, i64 d0, i64 d1, i64 d2, i64 d3) {
    for i in 0..6 { Native::poke64(t + i * 8, 0); }
    Native::poke32(t, 3);
    Native::poke32(t + 4, 4);
    Native::poke64(t + 8, t + 32);
    Native::poke32(t + 32, d0); Native::poke32(t + 36, d1); Native::poke32(t + 40, d2); Native::poke32(t + 44, d3);
}

// the shape of a convolution: one picture of h x w points with in_ch numbers each; out_ch filters of kernel x kernel; a step of stride points.
// same: the picture is widened with zeros so that the result has h / stride (rounded up) rows; else only the places where the filter fits.
// relu: numbers below zero become zero.
struct NpuShape {
    i64 h;
    i64 w;
    i64 in_ch;
    i64 out_ch;
    i64 kernel;
    i64 stride;
    bool same;
    bool relu;
}

struct NpuConv2d {
    bool ok;
    i64 code;                 // 0 when it worked, else the NNAPI error (-1: no NPU, -2: a shape that cannot be)
    i64 model;
    i64 comp;
    i64 in_count;             // numbers of the input: h * w * in_ch
    i64 out_count;            // numbers of the output: out_h * out_w * out_ch
    i64 out_h;
    i64 out_w;

    // f: the filters, out_ch x kernel x kernel x in_ch numbers (the last runs fastest); bias: out_ch numbers or null
    static NpuConv2d make(float^ f, float^ bias, NpuShape s) {
        NpuConv2d c;
        c.ok = false;
        c.code = -2;
        if s.h < 1 || s.w < 1 || s.in_ch < 1 || s.out_ch < 1 || s.kernel < 1 || s.stride < 1 { return c; }
        if !s.same && (s.kernel > s.h || s.kernel > s.w) { return c; }
        if s.same { c.out_h = (s.h + s.stride - 1) / s.stride; c.out_w = (s.w + s.stride - 1) / s.stride; }
        else { c.out_h = (s.h - s.kernel) / s.stride + 1; c.out_w = (s.w - s.kernel) / s.stride + 1; }
        c.in_count = s.h * s.w * s.in_ch;
        c.out_count = c.out_h * c.out_w * s.out_ch;
        c.code = -1;
        npu_init();
        if npu_dev == 0 { return c; }
        i64 pm = (i64)Mem::alloc(16);
        Native::poke64(pm, 0);
        i64 rc = Native::call1(npu_f_model_create, pm);
        if rc != 0 { c.code = rc; return c; }
        i64 model = Native::peek64(pm);
        c.model = model;
        char t[48];
        i64 ta = (i64)@t;
        npu_type4(ta, 1, s.h, s.w, s.in_ch);
        rc = Native::call2(npu_f_add_operand, model, ta);                                     // 0 the input
        npu_type4(ta, s.out_ch, s.kernel, s.kernel, s.in_ch);
        rc = rc + Native::call2(npu_f_add_operand, model, ta);                                // 1 the filters
        rc = rc + Native::call2(npu_f_add_operand, model, npu_type(3, s.out_ch, 0));          // 2 the bias
        for i in 0..4 { rc = rc + Native::call2(npu_f_add_operand, model, npu_type(1, 0, 0)); }      // 3 padding, 4 step across, 5 step down, 6 activation
        npu_type4(ta, 1, c.out_h, c.out_w, s.out_ch);
        rc = rc + Native::call2(npu_f_add_operand, model, ta);                                // 7 the output
        float^ b0 = bias;
        if bias == null {
            b0 = (float^)Mem::alloc(s.out_ch * 4 + 16);
            for i in 0..s.out_ch { b0[i] = 0.0; }
        }
        rc = rc + Native::call4(npu_f_set_value, model, 1, (i64)f, s.out_ch * s.kernel * s.kernel * s.in_ch * 4);
        rc = rc + Native::call4(npu_f_set_value, model, 2, (i64)b0, s.out_ch * 4);
        char v[16];
        i64 va = (i64)@v;
        i64 pad = 2;                                                                          // 1: same, 2: valid
        if s.same { pad = 1; }
        i64 act = 0;                                                                          // 0: none, 1: relu
        if s.relu { act = 1; }
        Native::poke32(va, pad); Native::poke32(va + 4, s.stride); Native::poke32(va + 8, s.stride); Native::poke32(va + 12, act);
        for i in 0..4 { rc = rc + Native::call4(npu_f_set_value, model, 3 + i, va + 4 * i, 4); }
        char list[32];
        i64 ins = (i64)@list;
        for i in 0..7 { Native::poke32(ins + 4 * i, i); }
        i64 outs = (i64)Mem::alloc(16);
        Native::poke32(outs, 7);
        rc = rc + Native::call6(npu_f_add_operation, model, 3, 7, ins, 1, outs);              // 3: CONV_2D
        i64 in0 = (i64)Mem::alloc(16);
        Native::poke32(in0, 0);
        rc = rc + Native::call5(npu_f_identify, model, 1, in0, 1, outs);
        rc = rc + Native::call2(npu_f_relax, model, 1);
        rc = rc + Native::call1(npu_f_finish, model);
        if rc != 0 { c.code = rc; return c; }
        i64 devs = (i64)Mem::alloc(16);
        Native::poke64(devs, npu_dev);
        i64 pc = (i64)Mem::alloc(16);
        Native::poke64(pc, 0);
        rc = Native::call4(npu_f_comp_create, model, devs, 1, pc);
        if rc != 0 { c.code = rc; return c; }
        c.comp = Native::peek64(pc);
        rc = Native::call1(npu_f_comp_finish, c.comp);
        if rc != 0 { c.code = rc; return c; }
        c.code = 0;
        c.ok = true;
        return c;
    }

    // x: in_count numbers (row by row, point by point, channel by channel); y: out_count numbers in the same order; false when the NPU says no
    bool run(self, float^ x, float^ y) {
        if !self.ok { return false; }
        i64 pe = (i64)Mem::alloc(16);
        Native::poke64(pe, 0);
        if Native::call2(npu_f_exec_create, self.comp, pe) != 0 { return false; }
        i64 ex = Native::peek64(pe);
        i64 rc = Native::call5(npu_f_exec_input, ex, 0, 0, (i64)x, self.in_count * 4);
        rc = rc + Native::call5(npu_f_exec_output, ex, 0, 0, (i64)y, self.out_count * 4);
        if rc == 0 { rc = Native::call1(npu_f_exec_compute, ex); }
        if npu_f_exec_free != 0 { Native::call1(npu_f_exec_free, ex); }
        return rc == 0;
    }

    void destroy(self) {
        if self.ok {
            if npu_f_comp_free != 0 { Native::call1(npu_f_comp_free, self.comp); }
            if npu_f_model_free != 0 { Native::call1(npu_f_model_free, self.model); }
            self.ok = false;
        }
    }
}

// ---------------------------------------------------------------- a whole network as one model on the NPU
// NpuNet net = NpuNet::make(h, w, ch);  the picture that goes in is tensor 0.  Each layer takes tensor numbers and gives the number of its result
// (-1: it could not be made; the net stays refused).  net.output(t) names a result; net.finish() builds it; net.run(x, y) gives the outputs one after
// another in y (net.out_total numbers; output k starts at net.out_at(k)).  Pictures are h x w x ch, the channel runs fastest.  The weights and biases
// are NOT copied: keep them until destroy().
struct NpuNet {
    bool ok;                  // finished and compiled
    i64 code;                 // 0, or the NNAPI error of the step that failed (-1: no NPU, -2: a layer that cannot be)
    i64 model;
    i64 comp;
    i64 operands;             // how many operands the model has
    i64 in_total;
    i64 out_total;
    i64[] t_op;               // of each tensor: its operand, and its size
    i64[] t_h;
    i64[] t_w;
    i64[] t_c;
    i64[] outs;               // the tensors that are results

    static NpuNet make(i64 h, i64 w, i64 ch) {
        NpuNet n;
        n.ok = false; n.code = -2; n.operands = 0; n.out_total = 0;
        n.t_op = arr(16); n.t_h = arr(16); n.t_w = arr(16); n.t_c = arr(16); n.outs = arr(8);
        n.in_total = h * w * ch;
        if h < 1 || w < 1 || ch < 1 { return n; }
        npu_init();
        if npu_dev == 0 { n.code = -1; return n; }
        i64 pm = (i64)Mem::alloc(16);
        Native::poke64(pm, 0);
        i64 rc = Native::call1(npu_f_model_create, pm);
        if rc != 0 { n.code = rc; return n; }
        n.model = Native::peek64(pm);
        n.code = 0;
        n.tensor(h, w, ch);
        return n;
    }

    // a new picture-sized operand; the tensor number
    i64 tensor(self, i64 h, i64 w, i64 ch) {
        char t[48];
        i64 ta = (i64)@t;
        npu_type4(ta, 1, h, w, ch);
        i64 rc = Native::call2(npu_f_add_operand, self.model, ta);
        if rc != 0 { self.code = rc; return -1; }
        self.t_op.push(self.operands);
        self.operands += 1;
        self.t_h.push(h); self.t_w.push(w); self.t_c.push(ch);
        return self.t_op.len - 1;
    }
    // a number of 32 bits, as an operand
    i64 number(self, i64 v) {
        i64 rc = Native::call2(npu_f_add_operand, self.model, npu_type(1, 0, 0));
        char b[8];
        Native::poke32((i64)@b, v);
        rc = rc + Native::call4(npu_f_set_value, self.model, self.operands, (i64)@b, 4);
        if rc != 0 { self.code = rc; }
        self.operands += 1;
        return self.operands - 1;
    }
    // filters (four sizes) or a bias (one size: d1 = d2 = d3 = 0) that stay
    i64 constant(self, float^ data, i64 d0, i64 d1, i64 d2, i64 d3) {
        char t[48];
        i64 ta = (i64)@t;
        i64 count = d0;
        i64 rc = 0;
        if d1 > 0 { npu_type4(ta, d0, d1, d2, d3); count = d0 * d1 * d2 * d3; rc = Native::call2(npu_f_add_operand, self.model, ta); }
        else { rc = Native::call2(npu_f_add_operand, self.model, npu_type(3, d0, 0)); }
        rc = rc + Native::call4(npu_f_set_value, self.model, self.operands, (i64)data, count * 4);
        if rc != 0 { self.code = rc; }
        self.operands += 1;
        return self.operands - 1;
    }
    // the operation kind with the operands ins and the one result operand
    void operation(self, i64 kind, i64[] ins, i64 result) {
        char a[64];
        i64 list = (i64)@a;
        for i in 0..ins.len { Native::poke32(list + 4 * i, ins[i]); }
        char b[8];
        i64 out = (i64)@b;
        Native::poke32(out, result);
        i64 rc = Native::call6(npu_f_add_operation, self.model, kind, ins.len, list, 1, out);
        if rc != 0 { self.code = rc; }
    }
    bool good(self, i64 t) { if self.code != 0 { return false; } if t < 0 || t >= self.t_op.len { self.code = -2; return false; } return true; }

    // out_ch filters of k x k over all channels (filters: out_ch x k x k x in_ch), a step, zeros of width pad around; bias: out_ch numbers
    i64 conv(self, i64 x, float^ filters, float^ bias, i64 out_ch, i64 k, i64 step, i64 pad) {
        if !self.good(x) { return -1; }
        i64 h = (self.t_h[x] + 2 * pad - k) / step + 1;
        i64 w = (self.t_w[x] + 2 * pad - k) / step + 1;
        if h < 1 || w < 1 || out_ch < 1 || k < 1 || step < 1 || bias == null || filters == null { self.code = -2; return -1; }
        i64[] ins = arr(12);
        ins.push(self.t_op[x]);
        ins.push(self.constant(filters, out_ch, k, k, self.t_c[x]));
        ins.push(self.constant(bias, out_ch, 0, 0, 0));
        for i in 0..4 { ins.push(self.number(pad)); }
        ins.push(self.number(step)); ins.push(self.number(step)); ins.push(self.number(0));
        i64 r = self.tensor(h, w, out_ch);
        if r < 0 { return -1; }
        self.operation(3, ins, self.t_op[r]);                       // CONV_2D
        return r;
    }
    // one filter of k x k for each channel (filters: 1 x k x k x ch)
    i64 depthwise(self, i64 x, float^ filters, float^ bias, i64 k, i64 step, i64 pad) {
        if !self.good(x) { return -1; }
        i64 h = (self.t_h[x] + 2 * pad - k) / step + 1;
        i64 w = (self.t_w[x] + 2 * pad - k) / step + 1;
        i64 ch = self.t_c[x];
        if h < 1 || w < 1 || k < 1 || step < 1 || bias == null || filters == null { self.code = -2; return -1; }
        i64[] ins = arr(12);
        ins.push(self.t_op[x]);
        ins.push(self.constant(filters, 1, k, k, ch));
        ins.push(self.constant(bias, ch, 0, 0, 0));
        for i in 0..4 { ins.push(self.number(pad)); }
        ins.push(self.number(step)); ins.push(self.number(step)); ins.push(self.number(1)); ins.push(self.number(0));
        i64 r = self.tensor(h, w, ch);
        if r < 0 { return -1; }
        self.operation(4, ins, self.t_op[r]);                       // DEPTHWISE_CONV_2D
        return r;
    }
    // the largest of every 2 x 2 points: half as large
    i64 pool2(self, i64 x) {
        if !self.good(x) { return -1; }
        if self.t_h[x] < 2 || self.t_w[x] < 2 { self.code = -2; return -1; }
        i64[] ins = arr(12);
        ins.push(self.t_op[x]);
        for i in 0..4 { ins.push(self.number(0)); }
        for i in 0..4 { ins.push(self.number(2)); }
        ins.push(self.number(0));
        i64 r = self.tensor(self.t_h[x] / 2, self.t_w[x] / 2, self.t_c[x]);
        if r < 0 { return -1; }
        self.operation(17, ins, self.t_op[r]);                      // MAX_POOL_2D
        return r;
    }
    // the same numbers as a new tensor (a joining of one): NNAPI on this phone refuses an operation that takes one tensor twice
    i64 copy(self, i64 x) {
        if !self.good(x) { return -1; }
        i64[] ins = arr(4);
        ins.push(self.t_op[x]); ins.push(self.number(3));
        i64 r = self.tensor(self.t_h[x], self.t_w[x], self.t_c[x]);
        if r < 0 { return -1; }
        self.operation(2, ins, self.t_op[r]);                       // CONCATENATION
        return r;
    }
    // twice as large, every point four times: four copies side by side in the channels, then the channels spread over 2 x 2
    i64 upsample2(self, i64 x) {
        if !self.good(x) { return -1; }
        i64 four = self.tensor(self.t_h[x], self.t_w[x], self.t_c[x] * 4);
        if four < 0 { return -1; }
        i64[] ins = arr(8);
        ins.push(self.t_op[x]);
        for i in 0..3 { i64 c = self.copy(x); if c < 0 { return -1; } ins.push(self.t_op[c]); }
        ins.push(self.number(3));                                   // along the channels
        self.operation(2, ins, self.t_op[four]);                    // CONCATENATION
        i64[] two = arr(4);
        two.push(self.t_op[four]);
        two.push(self.number(2));
        i64 r = self.tensor(self.t_h[x] * 2, self.t_w[x] * 2, self.t_c[x]);
        if r < 0 { return -1; }
        self.operation(5, two, self.t_op[r]);                       // DEPTH_TO_SPACE
        return r;
    }
    i64 add(self, i64 a, i64 other) {
        i64 b = other;
        if a == other { b = self.copy(a); }
        if !self.good(a) || !self.good(b) { return -1; }
        if self.t_h[a] != self.t_h[b] || self.t_w[a] != self.t_w[b] || self.t_c[a] != self.t_c[b] { self.code = -2; return -1; }
        i64[] ins = arr(4);
        ins.push(self.t_op[a]); ins.push(self.t_op[b]); ins.push(self.number(0));
        i64 r = self.tensor(self.t_h[a], self.t_w[a], self.t_c[a]);
        if r < 0 { return -1; }
        self.operation(0, ins, self.t_op[r]);                       // ADD
        return r;
    }
    // an operation of one tensor: 19 relu, 14 sigmoid
    i64 each(self, i64 x, i64 kind) {
        if !self.good(x) { return -1; }
        i64[] ins = arr(2);
        ins.push(self.t_op[x]);
        i64 r = self.tensor(self.t_h[x], self.t_w[x], self.t_c[x]);
        if r < 0 { return -1; }
        self.operation(kind, ins, self.t_op[r]);
        return r;
    }
    i64 relu(self, i64 x) { return self.each(x, 19); }
    i64 sigmoid(self, i64 x) { return self.each(x, 14); }

    // name a result (a copy of it: a result that another layer reads too would be refused)
    void output(self, i64 x) {
        i64 t = self.copy(x);
        if t < 0 { return; }
        self.outs.push(t);
        self.out_total += self.t_h[t] * self.t_w[t] * self.t_c[t];
    }
    // where output k starts in the numbers that run gives
    i64 out_at(self, i64 k) {
        i64 at = 0;
        for i in 0..k { i64 t = self.outs[i]; at += self.t_h[t] * self.t_w[t] * self.t_c[t]; }
        return at;
    }

    bool finish(self) {
        if self.code != 0 || self.outs.len == 0 { if self.code == 0 { self.code = -2; } return false; }
        char a[8];
        i64 ins = (i64)@a;
        Native::poke32(ins, self.t_op[0]);
        i64 list = (i64)Mem::alloc(4 * self.outs.len + 8);
        for i in 0..self.outs.len { Native::poke32(list + 4 * i, self.t_op[self.outs[i]]); }
        i64 rc = Native::call5(npu_f_identify, self.model, 1, ins, self.outs.len, list);
        rc = rc + Native::call2(npu_f_relax, self.model, 1);
        rc = rc + Native::call1(npu_f_finish, self.model);
        if rc != 0 { self.code = rc; return false; }
        i64 devs = (i64)Mem::alloc(16);
        Native::poke64(devs, npu_dev);
        i64 pc = (i64)Mem::alloc(16);
        Native::poke64(pc, 0);
        rc = Native::call4(npu_f_comp_create, self.model, devs, 1, pc);
        if rc != 0 { self.code = rc; return false; }
        self.comp = Native::peek64(pc);
        rc = Native::call1(npu_f_comp_finish, self.comp);
        if rc != 0 { self.code = rc; return false; }
        self.ok = true;
        return true;
    }

    // x: in_total numbers; y: out_total numbers; false when the NPU says no
    bool run(self, float^ x, float^ y) {
        if !self.ok { return false; }
        i64 pe = (i64)Mem::alloc(16);
        Native::poke64(pe, 0);
        if Native::call2(npu_f_exec_create, self.comp, pe) != 0 { return false; }
        i64 ex = Native::peek64(pe);
        i64 rc = Native::call5(npu_f_exec_input, ex, 0, 0, (i64)x, self.in_total * 4);
        for k in 0..self.outs.len {
            i64 t = self.outs[k];
            i64 size = self.t_h[t] * self.t_w[t] * self.t_c[t];
            rc = rc + Native::call5(npu_f_exec_output, ex, k, 0, (i64)y + self.out_at(k) * 4, size * 4);          // a pointer plus a number counts bytes
        }
        if rc == 0 { rc = Native::call1(npu_f_exec_compute, ex); }
        if npu_f_exec_free != 0 { Native::call1(npu_f_exec_free, ex); }
        return rc == 0;
    }

    void destroy(self) {
        if self.ok {
            if npu_f_comp_free != 0 { Native::call1(npu_f_comp_free, self.comp); }
            if npu_f_model_free != 0 { Native::call1(npu_f_model_free, self.model); }
            self.ok = false;
        }
    }
}

struct Npu {
    // true when NNAPI has a device that is not the reference CPU
    static bool available() {
        npu_init();
        return npu_dev != 0;
    }
}

