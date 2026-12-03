//! Owner of all Lisp objects and environments.
//! Responsible for their planting (allocation) and reaping (garbage collection).
//!
//! The instance of `Gardener` should be unique and long-lived.

const std = @import("std");
const testing = std.testing;
pub const Error = std.mem.Allocator.Error;

const Env = @import("Env.zig");
const lisp = @import("lisp.zig");
const LispObject = lisp.LispObject;

const Gardener = @This();

allocator: std.mem.Allocator,
symbol_table: SymbolTable,
/// Tracks `LispObject`s that are dynamically allocated by the
/// `Gardener` itself; does not include `nil`, `t`, `f`, or symbols.
/// Used for GC purpose.
objs: std.ArrayList(*const LispObject),
/// Tracks `Env`s for GC purpose.
envs: std.ArrayList(*Env),

nil: LispObject = .nil,
t: LispObject = .t,
f: LispObject = .f,

pub fn init(allocator: std.mem.Allocator) Gardener {
    return .{
        .allocator = allocator,
        .symbol_table = .init(allocator),
        .objs = .empty,
        .envs = .empty,
    };
}

pub fn deinit(self: *Gardener) void {
    for (self.envs.items) |env| {
        env.deinit();
        self.allocator.destroy(env);
    }
    self.envs.deinit(self.allocator);

    for (self.objs.items) |obj| {
        self.allocator.destroy(obj);
    }
    self.objs.deinit(self.allocator);

    self.symbol_table.deinit();
}

pub fn makeEnv(self: *Gardener, parent: ?*Env) Error!*Env {
    const ptr = try self.allocator.create(Env);
    errdefer self.allocator.destroy(ptr);

    ptr.* = .init(self.allocator, parent);
    // Seems unnecessary!
    // A freshly initialized Env doesn't own any memory,
    // so deinit does nothing.
    // Comment out this errdefer, and the test still passes.
    errdefer ptr.deinit();

    try self.envs.append(self.allocator, ptr);
    return ptr;
}

test makeEnv {
    try testing.checkAllAllocationFailures(
        testing.allocator,
        testMakeEnvImpl,
        .{},
    );
}
fn testMakeEnvImpl(allocator: std.mem.Allocator) !void {
    var gardener = Gardener.init(allocator);
    defer gardener.deinit();

    const chaos = try gardener.makeEnv(null);
    const gaia = try gardener.makeEnv(null);
    const rhea = try gardener.makeEnv(gaia);
    const hera = try gardener.makeEnv(rhea);
    const ares = try gardener.makeEnv(hera);
    const hebe = try gardener.makeEnv(hera);
    _ = chaos;
    _ = ares;
    _ = hebe;
}

fn allocateObject(self: *Gardener, obj: LispObject) Error!*LispObject {
    const ptr = try self.allocator.create(LispObject);
    errdefer self.allocator.destroy(ptr);

    ptr.* = obj;
    try self.objs.append(self.allocator, ptr);
    return ptr;
}

pub fn makeNil(self: *Gardener) *LispObject {
    return &self.nil;
}

pub fn makeTrue(self: *Gardener) *LispObject {
    return &self.t;
}

pub fn makeFalse(self: *Gardener) *LispObject {
    return &self.f;
}

pub fn makeInteger(self: *Gardener, value: i64) Error!*LispObject {
    return self.allocateObject(.{ .integer = value });
}

test makeInteger {
    const gpa = testing.allocator;
    var gardener = Gardener.init(gpa);
    defer gardener.deinit();

    const answer = try gardener.makeInteger(42);
    try testing.expectEqual(42, answer.integer);
}

pub fn makeSymbol(self: *Gardener, value: []const u8) Error!*LispObject {
    return self.symbol_table.intern(value);
}

test makeSymbol {
    const gpa = testing.allocator;
    var gardener = Gardener.init(gpa);
    defer gardener.deinit();

    const foo = try gardener.makeSymbol("FOO");
    try testing.expectEqualStrings("FOO", foo.symbol);

    const bar = try gardener.makeSymbol("2147483647");
    try testing.expectEqualStrings("2147483647", bar.symbol);

    const foo2 = try gardener.makeSymbol("FOO");
    try testing.expect(foo2 == foo);
}

pub fn makePair(
    self: *Gardener,
    car: *LispObject,
    cdr: *LispObject,
) Error!*LispObject {
    return self.allocateObject(.{
        .pair = .{ .car = car, .cdr = cdr },
    });
}

test makePair {
    const gpa = testing.allocator;
    var gardener = Gardener.init(gpa);
    defer gardener.deinit();

    const pair = try gardener.makePair(
        try gardener.makeSymbol("FOO"),
        try gardener.makeInteger(42),
    );

    try testing.expectEqualStrings("FOO", pair.pair.car.symbol);
    try testing.expectEqual(42, pair.pair.cdr.integer);
}

pub fn makeProcedure(
    self: *Gardener,
    params: *LispObject,
    body: *LispObject,
    env: *Env,
) Error!*LispObject {
    return self.allocateObject(.{
        .procedure = .{
            .params = params,
            .body = body,
            .env = env,
        },
    });
}

/// Owner of symbols.
const SymbolTable = struct {
    allocator: std.mem.Allocator,
    symbols_by_name: std.StringHashMap(*LispObject),

    fn init(allocator: std.mem.Allocator) SymbolTable {
        return .{
            .allocator = allocator,
            .symbols_by_name = .init(allocator),
        };
    }

    fn deinit(self: *SymbolTable) void {
        var iter = self.symbols_by_name.iterator();
        while (iter.next()) |entry| {
            const name = entry.key_ptr.*;
            const symbol = entry.value_ptr.*;
            self.allocator.destroy(symbol);
            self.allocator.free(name);
        }
        self.symbols_by_name.deinit();
    }

    /// Returns the unique symbol of the given name,
    /// allocating the symbol if it doesn't exist yet.
    fn intern(self: *SymbolTable, name: []const u8) Error!*LispObject {
        const result = try self.symbols_by_name.getOrPut(name);
        if (result.found_existing) return result.value_ptr.*;
        errdefer _ = self.symbols_by_name.remove(name);

        const name_owned = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(name_owned);

        const symbol = try self.allocator.create(LispObject);
        symbol.* = .{ .symbol = name_owned };
        result.key_ptr.* = name_owned;
        result.value_ptr.* = symbol;
        return symbol;
    }

    test intern {
        try testing.checkAllAllocationFailures(
            testing.allocator,
            testInternImpl,
            .{},
        );
    }
    fn testInternImpl(allocator: std.mem.Allocator) !void {
        var symbol_table = SymbolTable.init(allocator);
        defer symbol_table.deinit();

        const foo = try symbol_table.intern("FOO");
        try testing.expectEqualStrings("FOO", foo.symbol);

        const foo2 = try symbol_table.intern("FOO");
        try testing.expect(foo2 == foo);

        const bar = try symbol_table.intern("bar");
        try testing.expectEqualStrings("bar", bar.symbol);

        const foo3 = try symbol_table.intern("FOO");
        try testing.expect(foo3 == foo);
    }
};
