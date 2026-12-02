const std = @import("std");

const Env = @import("Env.zig");

pub const LispObject = union(enum) {
    nil,
    t,
    f,
    integer: i64,
    /// Does not own its name string;
    /// both directly owned by `SymbolTable`.
    symbol: []const u8,
    pair: Pair,
    procedure: Procedure,
};

pub const Pair = struct {
    car: *LispObject,
    cdr: *LispObject,
};

pub const Procedure = struct {
    params: *LispObject,
    body: *LispObject,
    env: *Env,
};
