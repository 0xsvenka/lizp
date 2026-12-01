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
/// This field tracks `LispObject`s that are dynamically allocated by the `Gardener`.
/// Not including symbols, which are managed by `symbol_table`.
/// Used for GC purpose.
objs: std.AutoHashMap(*const LispObject, void),
/// This field tracks `Env`s that are dynamically allocated by the `Gardener`.
/// Used for GC purpose.
envs: std.AutoHashMap(*Env, void),

nil: LispObject = .nil,
t: LispObject = .t,
f: LispObject = .f,

pub fn init(allocator: std.mem.Allocator) Gardener {
    return .{
        .allocator = allocator,
        .symbol_table = .init(allocator),
        .objs = .init(allocator),
        .envs = .init(allocator),
    };
}

pub fn deinit(self: *Gardener) void {
    var envs_iter = self.envs.keyIterator();
    while (envs_iter.next()) |ptr| {
        const env = ptr.*;
        env.deinit();
        self.allocator.destroy(env);
    }
    self.envs.deinit();

    var objs_iter = self.objs.keyIterator();
    while (objs_iter.next()) |ptr| {
        self.allocator.destroy(ptr.*);
    }
    self.objs.deinit();

    self.symbol_table.deinit();
}

pub fn makeEnv(self: *Gardener, parent: ?*Env) Error!*Env {
    const ptr = try self.allocator.create(Env);
    errdefer self.allocator.destroy(ptr);

    ptr.* = .init(self.allocator, parent);
    errdefer ptr.deinit();

    try self.envs.put(ptr, {});
    return ptr;
}

fn allocateObject(self: *Gardener, obj: LispObject) Error!*LispObject {
    const ptr = try self.allocator.create(LispObject);
    errdefer self.allocator.destroy(ptr);

    ptr.* = obj;

    try self.objs.put(ptr, {});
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

pub fn makeFunction(
    self: *Gardener,
    params: *LispObject,
    body: *LispObject,
    env: *Env,
) Error!*LispObject {
    return self.allocateObject(.{
        .function = .{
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
        if (self.symbols_by_name.get(name)) |symbol| {
            return symbol;
        }

        const name_owned = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(name_owned);

        const symbol = try self.allocator.create(LispObject);
        errdefer self.allocator.destroy(symbol);

        symbol.* = .{ .symbol = name_owned };

        try self.symbols_by_name.put(name_owned, symbol);
        return symbol;
    }
};
