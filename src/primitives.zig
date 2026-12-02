const std = @import("std");

const lisp = @import("lisp.zig");
const LispObject = lisp.LispObject;

fn car(obj: *const LispObject) *LispObject {
    switch (obj.*) {
        .pair => |pair| {
            return pair.car;
        },
        else => unreachable, // TODO: throw exception
    }
}

fn setCar(obj: *LispObject, new_car: *LispObject) void {
    switch (obj.*) {
        .pair => |*pair| {
            pair.car = new_car;
        },
        else => unreachable, // TODO: throw exception
    }
}

/// Compares object identities.
pub fn eq(a: *const LispObject, b: *const LispObject) bool {
    return a == b;
}

/// Compares object values.
///
/// It works by dispatching on `a`'s type. If the type is `integer` or `pair`,
/// then apply the corresponding comparison rule; otherwise, simply call `eq`.
pub fn equal(a: *const LispObject, b: *const LispObject) bool {
    switch (a.*) {
        .integer => {
            return b.* == .integer and a.integer == b.integer;
        },
        .pair => {
            return b.* == .pair and
                equal(a.pair.car, b.pair.car) and
                equal(a.pair.cdr, b.pair.cdr);
        },
        else => {
            return eq(a, b);
        },
    }
}
