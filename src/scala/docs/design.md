# Scala design

Why this package is shaped the way it is. Written for whoever changes it next; consumers do not
need any of it. What each class does is in its own doc comment.

The package ports Scala 3's concepts the way [`Rx`](../../rx) ports ReactiveX: the vocabulary and
the semantics are Scala's, the surface is Nevermore's. Where the two pull in different directions
the rules below decide, and they are applied the same way in every module. Break one in one place
and the collections stop composing.

## The rules every module follows

**Indexes start at 1.** `Apply(1)` is the first element, `ZipWithIndex` counts from 1, enum
ordinals and product elements start at 1, and `Slice(from, to)` includes both ends like
`string.sub`. A port that kept Scala's 0-based indexes would be off by one against every Luau
array it touches. Counts (`Take(n)`, `Drop(n)`, `Grouped(n)`) are unchanged.

**"Not found" is `nil`, absence that composes is `Option`.** `IndexOf` returns `number?` rather
than `-1`. Anything Scala returns as an `Option` (`Find`, `HeadOption`, `HashMap:Get`) still is
one.

**Collections never hold `nil`; `Option`, `Either`, `Try` and `Lazy` may.** A Luau array cannot
represent a `nil` element, so a collection that accepted one would silently lose it. A `nil`
element, key or value is an error, and so is a callback that makes elements (`Map`, `FlatMap`,
`tabulate`) and returns `nil`. `nil` is Luau's unit, so `Try.of` of a function that returns
nothing has to be able to succeed with it.

**Equality is `==`.** Every value class defines `__eq`, and every lookup (`Contains`, `IndexOf`,
`Distinct`, set membership, map keys, pattern literals) uses `==`. Luau only calls `__eq` when both
operands share the metamethod, so two different classes are never equal, and a sequence is never
equal to a set.

Luau also calls `__eq` when both operands are the same object. So every `__eq` here starts with
`if rawequal(self, other) then return true end`: an object is equal to itself whatever it holds,
NaN included, as in Scala, whose `equals` starts with a reference check. Without it a value that
holds NaN would not be equal to itself, `table.find({ x }, x)` would be `nil`, and a set would
refuse it. Fields and elements are then compared with plain `==`, once each, so
`Option.some(0 / 0) == Option.some(0 / 0)` and `List.of(0 / 0) == List.of(0 / 0)` are false.
`List`'s `==` and `SameElements` stop at a tail that both lists share, as Scala's do, and a
`LazyList` is equal to itself without computing anything.

Keys that have value equality (tuples, case classes, Roblox datatypes such as `Color3`) cannot be
found through a Luau table, which hashes them by identity. `ScalaKeyIndex` keeps them apart and
scans them. That scan is the price of `HashMap.of(Tuple.new(1, 2), "a"):Get(Tuple.new(1, 2))`
working at all. A key that is not equal to itself (NaN, or an upstream `Tuple` that holds NaN)
could never be found again, so sets and maps refuse it.

**Iteration order is insertion order.** Scala leaves the order of `HashSet` and `HashMap`
unspecified. Here it is specified, because unspecified order in Luau means "whatever `next`
does", which makes tests and replicated state flaky.

**By-name parameters become functions only where laziness is the point.** Conditional
constructors (`Option.when`, `Either.cond`, `Try.of`) take a function. Fallbacks have an eager form
and a `Lazy` form (`GetOrElse` / `GetOrElseLazy`, `OrElse` / `OrElseLazy`). `Fold` always takes
functions. Everything else takes a value.

**One declared result means exactly one result.** A Luau function can return any number of
values, and the extra results of a callback would otherwise leak into the caller's next call. A
method whose signature returns one value returns exactly one, whatever its callback returned:
the code writes `return (f(value))`. The members that pass every result on are the ones that
exist to compose functions (`Scala.identity`, `andThen`, `compose`, `chain`, `pipe`, `curried`,
`uncurried`, `tupled` and `untupled`, so that `untupled(tupled(f))` behaves like `f`), the
function given to `For:Yield` or `For:ForEach`, and the two results of a `HashMap` callback.

**A `HashMap` callback receives a key and a value, and returns two values where it makes an
entry**, as Scala 3 untuples the parameters of a function. `HashMap:Map(f)` always needs both
results; code that wants one value per entry converts first: `map:To(List)` for a list of pairs,
or `List.from(map:Values())`. `map:Keys()` and `map:Values()` are plain arrays, which a
comprehension cannot use as a generator.

**A compare function that returns NaN means a tie.** `Ordering:Compare` and every sort read it
as 0, so a comparator written as `a - b` keeps working when both sides are `math.huge`, and the
tied elements keep their order.

**One rendering rule.** `tostring` reads like Scala (`Some(1)`, `List(1, 2)`, `HashMap(a -> 1)`,
`Point(1, 2)`). A value shown inside another value, by a `__tostring`, by `MkString` or by an
error message, goes through `ScalaRunTime.stringOf`: plain `tostring`, except that a `Tuple`
renders as `(a, b)`, and so do the tuples inside it. No module keeps its own copy.

**Errors are strings.** Luau has no exception hierarchy. A runtime failure is
`error("[Class.Method] - message")`, a bad argument fails an `assert` with `Bad <parameter>`, and
`Try` holds whatever was thrown.

**Instances are immutable.** Every instance and the arrays inside it are frozen. `Lazy` and
`LazyList` remember what they computed, and are the only classes whose instances are not frozen.

**Classes that are not collections stay plain.** `Either`, `Try`, `Lazy`, `Ordering`,
`PartialFunction` and `Pattern` have no `__iter` and no `__len`, not even ones that raise. Their
doc comments point to `ForEach`, `Fold` and `ToOption` instead. `Option` is iterable, as Scala's
`Option` is an `IterableOnce`.

**`isX(value)` keeps the house form** `DuckTypeUtils.isImplementation(Class, value)`, which is also
true for the class table itself, as `Maid.isMaid(Maid)` is upstream. A function that hands its
argument back as its result or shares its cells (`List.from`, `IArray.from`, `LazyList.from`, the
tail of `List.cons`) tests `getmetatable(value) == Class` instead, so `List.from(List)` is an
error and never returns the class table.

## Modules form a strict dependency order

Luau modules cannot require each other in a cycle (it is a type error), and Scala's standard
library is full of cycles: `Option.toRight` builds an `Either` while `Either.toOption` builds an
`Option`; `List.groupBy` builds a `Map` while `Map.toList` builds a `List`.

A module only requires modules that come before it in this order:

1. `ScalaRunTime`, which every module may use to render values, then `PartialFunction`, `Option`
   and `Lazy`.
2. `ScalaKeyIndex` and `ScalaArrayOps`, the storage and the algorithms of the collections.
3. `Either`, `Try`, `Ordering`, and `Using`, which is built on `Try`.
4. `CaseClass`, `ScalaEnum`, which is built on it, and `For`, which requires no other class: it
   calls `FlatMap`, `Map`, `WithFilter` and `ForEach` on whatever it is given.
5. `HashSet`, then `HashMap`, then the sequences `List`, `IArray` and `LazyList`, which do not
   require each other, then `Range`, which is built on `IArray`.
6. `Pattern`, which requires every class it can take apart, then `Match`, and `Scala` on top,
   which requires everything.

The bridge package `rx-scala` sits above all of them. `ObservableMonad` requires no class of this
package, only `Rx` and `Maid`; `RxScalaUtils` requires it and the classes it converts.

Two consequences are visible in the API:

- A conversion lives on the **richer** type. `Either.fromOption` is Scala's `toRight`,
  `Try.fromEither` is `toTry`, `Scala.lift` is `PartialFunction.lift`. The lower class's doc
  comment says where its Scala method went.
- Converting between collections goes through `To(factory)` and `from(source)`, Scala's own
  `xs.to(List)`. That is why there is no `ToList()`. The only direct conversions go to a class
  that comes earlier: `ToSet()` and `ToMap()` on the sequences, and `Range:ToIArray()`.

`ScalaArrayOps.toArray` is the single place one collection reads another's elements. A value is
iterable when it is a plain array, or when its class table itself (read with `rawget`, not through
an `__index` chain) has both `ToArray` and `Size`. `toArray` checks every array it returns for
holes, so an array with a hole is always an error that ends in `nil cannot be an element`, never
a collection that is silently shorter. Nothing reaches into another class's private fields;
`Match` calling `Pattern`'s `_matchInto` is the one exception, and the two ship together.

## One set of algorithms

`ScalaArrayOps` holds the collection algorithms once, over plain arrays, the way Scala's
`ArrayOps` does, and they are tested there. Its functions take plain arrays only and always return
a new array (only `toArray` can return its input), so a result can be frozen and wrapped without
another copy. `IArray` and `HashSet` wrap its results directly. `List` is a real cons list (O(1)
prepend and tail, structure shared): it walks its cells for queries and for one-pass
transformations such as `Map` and `Filter`, and goes through an array and `ScalaArrayOps` for the
operations that need the whole sequence at once, such as `Sorted`, `GroupBy`, `Distinct` and
`Sliding`. `LazyList` computes its elements itself, one at a time. `Range` computes from its
start, end and step, and returns an `IArray` from a transformation. A collection method asserts
its own arguments (`Bad f`, `Bad predicate`) before it calls `ScalaArrayOps`.

Updates copy. `HashMap:Updated` is O(n), not the O(log n) of Scala's trie. A persistent trie needs
a hash for every key, and Luau exposes none for tables, functions or instances. Build large
collections in one call with `from`.

No collection method recurses once per element: they are loops, so a list of 100,000 elements
works. Calls that go through C (metamethods, coroutines, `table.sort` or `string.gsub` calling
back into Luau) nest only about 200 deep, so a design must not nest one of those per element
either. `CaseClass` compares and prints instances nested in each other's fields without
recursion for the same reason.

## Typing

The classes follow the standard Nevermore pattern (`typeof(setmetatable(...))`) and are checked in
strict mode with the old solver, which shapes a few things:

- `__iter` is declared in the metatable type with `any` elements. Typing it with the element type
  makes the metatable type depend on `T`, and two instantiations then stop being the same class.
- Callbacks passed to generic methods have unknown parameter types until the call is resolved, so
  arithmetic on an un-annotated lambda parameter is an error. The examples annotate them.
  Callback types return a value (`-> U`), so a callback that is only called for what it does
  ends with `return nil` in strict mode; `Try.of` and the callbacks of `Using` are the exceptions.
- Parameters that accept any iterable are typed `any`. The old solver cannot express "an array or
  any class with `ToArray`", and a metatable class is not a subtype of a table type with the same
  methods.
- A local annotated with a class type checks only where the value is made:
  `local a: Option.Option<number> = Option.some(1)` works, but the same annotation on a value that
  came from elsewhere gives `Expected this to be 'Option', but got 'Option'`. That is why
  `Scala.None` and `Scala.Nil` are typed `any`. The same limit rejects some `==` between two
  values of one class (cast one side to `any`) and method calls in a generic `for` directly over
  an array of instances (use `ipairs`).
- `CaseClass.define` and `ScalaEnum.define` make classes while the game runs, which Luau cannot
  see. `CaseClass.define` returns a `Companion<any>`, whose instances are `any`, and
  `ScalaEnum.define` returns `any`. Their doc comments show how to describe the instances with
  `CaseClass.Instance` or `ScalaEnum.Case` and cast the result.

## Testing

Every public member has its own `describe` block. The specs are type checked in strict mode like
the sources, and run under Jest through the package's `test/` place. Never compare class instances
with `toEqual`, which reads raw fields; use `==`, which is what the classes define. Specs pin the
decisions above, such as `x == x` for a value that holds NaN and exactly one result where one is
declared (`select("#", ...)`), and the `rx-scala` specs check that unsubscribing cleans up every
subscription an operator made. A test never yields its own thread, and stays well under the five
seconds Jest gives it.
