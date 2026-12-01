const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;

const Gardener = @import("Gardener.zig");
const lisp = @import("lisp.zig");
const LispObject = lisp.LispObject;

const Env = @This();

bindings: std.AutoHashMap(*const LispObject, *LispObject),
parent: ?*Env,

pub fn init(allocator: Allocator, parent: ?*Env) Env {
    return .{
        .bindings = .init(allocator),
        .parent = parent,
    };
}

pub fn deinit(self: *Env) void {
    self.bindings.deinit();
}

/// Supports chain lookup.
pub fn get(
    self: *const Env,
    name: *const LispObject,
) error{UnboundSymbol}!*LispObject {
    if (self.bindings.get(name)) |value| return value;
    var maybe_parent = self.parent;
    while (maybe_parent) |parent| {
        if (parent.bindings.get(name)) |value| return value;
        maybe_parent = parent.parent;
    }
    return error.UnboundSymbol;
}

/// Creates or changes local binding.
/// Operates only on `self` and does not affect its ancestors.
pub fn def(
    self: *Env,
    name: *const LispObject,
    value: *LispObject,
) Allocator.Error!void {
    try self.bindings.put(name, value);
}

/// Changes the nearest binding up the chain.
pub fn set(
    self: *Env,
    name: *const LispObject,
    value: *LispObject,
) error{UnboundSymbol}!void {
    if (self.bindings.getPtr(name)) |ptr| {
        ptr.* = value;
        return;
    }
    var maybe_parent = self.parent;
    while (maybe_parent) |parent| {
        if (parent.bindings.getPtr(name)) |ptr| {
            ptr.* = value;
            return;
        }
        maybe_parent = parent.parent;
    }
    return error.UnboundSymbol;
}

test Env {
    const gpa = testing.allocator;
    var gardener = Gardener.init(gpa);
    defer gardener.deinit();

    var parent_env = Env.init(gpa, null);
    defer parent_env.deinit();
    var child_env = Env.init(gpa, &parent_env);
    defer child_env.deinit();

    const foo = try gardener.makeSymbol("foo");
    const bar = try gardener.makeSymbol("bar");

    try testing.expectError(
        error.UnboundSymbol,
        parent_env.set(foo, gardener.makeNil()),
    );

    try testing.expectError(error.UnboundSymbol, parent_env.get(foo));

    try parent_env.def(foo, gardener.makeFalse());
    {
        const parent_foo = try parent_env.get(foo);
        const child_foo = try child_env.get(foo);
        try testing.expect(parent_foo.* == .f);
        try testing.expect(child_foo == parent_foo);
    }

    try child_env.def(foo, try gardener.makeInteger(42));
    {
        const parent_foo = try parent_env.get(foo);
        const child_foo = try child_env.get(foo);
        try testing.expect(parent_foo.* == .f);
        try testing.expectEqual(42, child_foo.integer);
    }

    try parent_env.def(foo, try gardener.makeSymbol("FOO"));
    {
        const parent_foo = try parent_env.get(foo);
        const child_foo = try child_env.get(foo);
        try testing.expectEqualStrings("FOO", parent_foo.symbol);
        try testing.expectEqual(42, child_foo.integer);
    }

    try parent_env.def(bar, gardener.makeNil());
    try child_env.set(bar, try gardener.makePair(
        try gardener.makeSymbol("bar"),
        try gardener.makeInteger(12345),
    ));
    {
        const parent_bar = try parent_env.get(bar);
        const child_bar = try child_env.get(bar);
        try testing.expectEqualStrings("bar", parent_bar.pair.car.symbol);
        try testing.expectEqual(12345, parent_bar.pair.cdr.integer);
        try testing.expect(child_bar == parent_bar);
    }
}
