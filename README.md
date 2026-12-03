# lizp

A simple Lisp implementation, written in Zig.

## TODO

- Lisp exception system
- Refactor errors, unify error type style in files
- Refactor tests, make them more unified, more "unit", more concise
- Primitive procedures
- Decide whether to change `Env` impl from hashmap to arraylist
- Evaluator

### Less urgent

- Handle cyclic pairs (e.g., `(set-cdr! a a)`)
- Complete the reader
  - Flawed integer parsing
  - Quasiquote
  - Refactor reader, it's still somewhat messy
- Error details in `Reader`
- Garbage collection
  - Currently, `Gardener` simply frees everything at `deinit()`

## Style guide

### Control flow

Simple, special cases (e.g., early returns) go first.

No `else` branch directly following `return`, i.e., write `if A then return end B` instead of `if A then return else B end`.

### Tests

Unit tests should be "unit". Don't depend on too much stuff outside the same file.

Extremely simple things don't need unnecessary testing.

TODO: When to test against OOM (`testing.checkAllAllocationFailures`)?

### Doc comments

Only give necessary additional information, DRY.

### Blank lines

Use blank lines to group strongly related statements, esp. when there are multiple such groups. Do not overuse.

Prefer a blank line after `errdefer` statement. This makes it visually easier to analyze on-error control paths.

### Structs

If something has no inner state, don't make it a struct.

### Constness of `LispObject`s

In general, `LispObject`s are passed around via `*LispObject` pointers.

- For parameters, prefer `*const LispObject`
  - Prevents accidental mutation
  - When necessary, use `*LispObject` instead, e.g.:
    - To mutate the object
    - The object itself will be passed somewhere else, e.g., stored in the `car`/`cdr` field of another object
- For return values, prefer `*LispObject`
  - This allows the returned pointer to be used anywhere, in both const and non-const contexts
  - When necessary, use `*const LispObject` instead
    - Although I haven't come up with any such scenario

The only allowed mutation on a `LispObject` is modifying the `car`/`cdr`, provided that this object is a pair. **NEVER** mutate any other type of object.
