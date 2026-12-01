const std = @import("std");
const testing = std.testing;

const Gardener = @import("Gardener.zig");
const lisp = @import("lisp.zig");
const LispObject = lisp.LispObject;

const Env = @This();

bindings: std.AutoHashMap(*const LispObject, *LispObject),
parent: ?*const Env,

pub fn init(allocator: std.mem.Allocator, parent: ?*const Env) Env {
    return .{
        .bindings = .init(allocator),
        .parent = parent,
    };
}

pub fn deinit(self: *Env) void {
    self.bindings.deinit();
}

pub fn get(self: *const Env, name: *const LispObject) ?*LispObject {
    if (self.bindings.get(name)) |value| return value;
    if (self.parent) |parent| return parent.get(name);
    return null;
}

pub fn put(
    self: *Env,
    name: *const LispObject,
    value: *LispObject,
) std.mem.Allocator.Error!void {
    try self.bindings.put(name, value);
}

test Env {
    const gpa = testing.allocator;
    var gardener = @import("Gardener.zig").init(gpa);
    defer gardener.deinit();

    var parent_env = Env.init(gpa, null);
    defer parent_env.deinit();
    var child_env = Env.init(gpa, &parent_env);
    defer child_env.deinit();

    const foo = try gardener.makeSymbol("foo");
    const bar = try gardener.makeSymbol("bar");

    try parent_env.put(foo, gardener.makeFalse());
    try testing.expect(parent_env.get(foo).?.* == .f);
    try testing.expect(parent_env.get(bar) == null);
    try testing.expect(child_env.get(foo).?.* == .f);
    try testing.expect(child_env.get(bar) == null);

    try child_env.put(foo, try gardener.makeInteger(42));
    try testing.expect(parent_env.get(foo).?.* == .f);
    try testing.expect(parent_env.get(bar) == null);
    try testing.expectEqual(42, child_env.get(foo).?.integer);
    try testing.expect(child_env.get(bar) == null);

    try parent_env.put(foo, try gardener.makeSymbol("FOO"));
    try testing.expectEqualStrings("FOO", parent_env.get(foo).?.symbol);
    try testing.expect(parent_env.get(bar) == null);
    try testing.expectEqual(42, child_env.get(foo).?.integer);
    try testing.expect(child_env.get(bar) == null);

    try child_env.put(bar, try gardener.makePair(
        try gardener.makeSymbol("bar"),
        try gardener.makeInteger(12345),
    ));
    try testing.expectEqualStrings("FOO", parent_env.get(foo).?.symbol);
    try testing.expect(parent_env.get(bar) == null);
    try testing.expectEqual(42, child_env.get(foo).?.integer);
    try testing.expectEqualStrings("bar", child_env.get(bar).?.pair.car.symbol);
    try testing.expectEqual(12345, child_env.get(bar).?.pair.cdr.integer);
}
