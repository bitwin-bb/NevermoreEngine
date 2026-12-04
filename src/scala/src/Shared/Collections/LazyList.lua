--!strict
--[=[
	A sequence whose elements are computed one by one, the first time they are read, and remembered
	from then on. A lazy list may have no end. Use it for a sequence that is expensive to compute and
	is often only read in part, for one that goes on forever, such as the waves of a survival game,
	or to chain steps over a large source without building a collection for every step.

	https://www.scala-lang.org/api/current/scala/collection/immutable/LazyList.html

	```lua
	-- The health of the enemies of every wave. There is no last wave.
	local waveHealth = LazyList.iterate(100, function(health: number)
		return math.floor(health * 1.25)
	end)

	print(waveHealth:Take(5):MkString(", ")) --> 100, 125, 156, 195, 243
	print(waveHealth:IndexWhere(function(health: number)
		return health > 1000
	end)) --> 12
	```

	A method that transforms a lazy list, such as [LazyList.Map] or [LazyList.Filter], returns
	another lazy list at once and runs nothing. Its function runs when an element of the result is
	read, once for every element that is read, and never for the others.

	```lua
	local calls = 0
	local squares = LazyList.from(1):Map(function(n: number)
		calls += 1
		return n * n
	end)

	print(calls) --> 0
	print(squares:Find(function(square: number)
		return square > 50
	end)) --> Some(64)
	print(calls) --> 8
	print(squares:Take(3):MkString(", ")) --> 1, 4, 9
	print(calls) --> 8
	```

	The pairs that [LazyList.Zip], [LazyList.ZipWithIndex] and similar methods return are Nevermore
	[Tuple]s, which can be written to. Treat them as read-only, as Scala's tuples are: a lazy list
	remembers its elements, so writing to one changes what the list holds from then on.

	`tostring` shows the elements that are computed so far, and never computes one.

	```lua
	local doubled = LazyList.of(1, 2, 3):Map(function(n: number)
		return n * 2
	end)

	print(doubled) --> LazyList(<not computed>)
	print(doubled:Apply(2)) --> 4
	print(doubled) --> LazyList(2, 4, <not computed>)
	print(doubled:Force()) --> LazyList(2, 4, 6)
	```

	A list can be defined by recursion, with [LazyList.cons] in place of Scala's `#::`. The function
	that gives the rest of the list runs when the rest is first read.

	```lua
	local function fibonacciFrom(a: number, b: number): LazyList.LazyList<number>
		return LazyList.cons(a, function()
			return fibonacciFrom(b, a + b)
		end)
	end

	print(fibonacciFrom(0, 1):Take(10):MkString(", ")) --> 0, 1, 1, 2, 3, 5, 8, 13, 21, 34
	```

	A generic `for` loop yields the position and the value of every element, computing them as it
	goes, so it can stop anywhere in an infinite list. `#list` computes the whole list and is its
	size.

	```lua
	for index, square in LazyList.from(1):Map(function(n: number)
		return n * n
	end) do
		if square > 10 then
			break
		end

		print(index, square)
	end
	--> 1 1
	--> 2 4
	--> 3 9
	```

	Lazy lists compare by value: two of them are `==` when they hold equal elements in the same
	order. Comparing computes both lists as far as it needs to, and stops at the first difference,
	so unlike the other collections it runs the functions that compute the elements, and raises
	their errors. A list is equal to itself without computing anything, and two lists stop being
	compared where both reach the same place: the same object, as when they share a tail, or a list
	that took over the elements of the other, as the rest of a [LazyList.cons] does with the list
	its function returned, and as `Drop(1)` does with `Tail()` of the same list. From there they are
	equal, even when the elements left hold NaN, which is not equal to itself.

	:::info
	Positions are 1-based: [LazyList.Apply] of 1 is the first element, [LazyList.ZipWithIndex]
	starts at 1, and [LazyList.Slice] includes both of its ends. A search that finds nothing returns
	`nil`, where Scala returns `-1`. Scala's operators are methods here: `#::` is [LazyList.cons],
	`+:` is [LazyList.Prepended], `:+` is [LazyList.Appended], `++` is [LazyList.Concat], and
	`lazyList(n)` is [LazyList.Apply].
	:::

	:::info
	A lazy list cannot hold `nil`. A function that returns `nil` for an element errors when that
	element is computed. An element whose computation errors is not remembered: the error reaches
	whoever read the element as it was raised, and the next read runs the function again, as a Scala
	`lazy val` does. A function that has returned a lazy list, the one given to [LazyList.cons] or to
	[LazyList.FlatMap], is not called again when computing the first element of that list errors:
	the next read goes on computing that list, where Scala calls the function again.
	:::

	:::info
	A list whose computation needs the very element it is computing, such as a [LazyList.Map] whose
	function reads the list that the `Map` returns, calls itself until Luau raises a stack overflow
	error. Scala raises "self-referential LazyList or a derivation thereof has no more elements".
	:::

	:::info
	Luau has no by-name parameters, so the head given to [LazyList.cons] and the element given to
	[LazyList.Prepended] are values: those lists know their first element at once, where Scala
	computes it when it is first read. Only the rest of the list is computed later.
	:::

	:::info
	Scala's `LazyList` also has the methods of the other sequences that need the whole list, such
	as `sorted`, `groupBy` and `sliding`. Here they belong to [List] and [IArray]: cut the list and
	convert it, as in `lazyList:Take(100):To(List)`. [LazyList.KnownSize] gives the size of a list
	that is completely computed, where Scala's `knownSize` only knows that an empty list is empty.
	:::

	:::warning
	A method that reads every element, such as [LazyList.Size], [LazyList.ToArray],
	[LazyList.FoldLeft] or `==` between two equal lists, never returns for an infinite list, and
	neither does a strict collection that is given one, as in `List.from(LazyList.from(1))`. Cut the
	list first, with [LazyList.Take] or [LazyList.TakeWhile].
	:::

	:::warning
	A lazy list keeps every element it has computed for as long as it is referenced. Holding on to
	the start of a long list keeps all of its computed elements in memory.
	:::

	:::warning
	A function given to a lazy list should not yield. While it waits, another thread that reads the
	same element runs the function again, and the result that is ready first is the one that every
	reader sees. `#list` and `==` cannot wait at all: Luau does not let a function yield while a
	metamethod runs it, so a function that yields while one of them computes its element raises
	"attempt to yield across metamethod/C-call boundary". Read such a list with a method, such as
	[LazyList.ForEach], [LazyList.Apply] or [LazyList.ToArray], which can wait. A generic `for`
	loop can wait in Roblox, but not in every Luau runtime outside it (Lune 0.10 raises the same
	error), so code that also runs outside Roblox should use a method too.
	:::

	:::tip
	Reading the element at position `n` takes time proportional to `n`, and so do [LazyList.Size]
	and [LazyList.Last]. [LazyList.cons] and [LazyList.Prepended] take constant time. Every
	transformation adds a step on top of the list, and computing an element goes down through all of
	them: some thousands of steps on top of each other work, more raise a stack overflow error.
	Skipping elements, as [LazyList.Filter], [LazyList.Drop] or [LazyList.FlatMap] can, runs in a
	loop however many elements are skipped. [LazyList.Distinct] and [LazyList.DistinctBy] compare an
	element that a different object can be equal to, such as a [Tuple], one by one with the such
	elements already passed, so reading `n` of them takes time proportional to the square of `n`.
	:::

	@class LazyList
]=]

local require = require(script.Parent.loader).load(script)

local DuckTypeUtils = require("DuckTypeUtils")
local HashMap = require("HashMap")
local HashSet = require("HashSet")
local Option = require("Option")
local Ordering = require("Ordering")
local PartialFunction = require("PartialFunction")
local ScalaArrayOps = require("ScalaArrayOps")
local ScalaKeyIndex = require("ScalaKeyIndex")
local ScalaRunTime = require("ScalaRunTime")
local Tuple = require("Tuple")

local LazyList = {}
LazyList.ClassName = "LazyList"
LazyList.__index = LazyList

export type LazyList<T> = typeof(setmetatable(
	{} :: {
		-- The first element, which is nil when the list is empty or not computed yet
		_head: T,
		-- The list of the other elements, a LazyList<T>. Typed any because a type that refers to
		-- itself is printed in full in every type error that mentions it.
		_tail: any,
		-- Computes the head and the tail. It is nil once they are computed.
		_thunk: (() -> (any, any, any))?,
		-- The list whose head and tail this cell took over, when it did
		_origin: any,
	},
	{} :: typeof({
		__index = LazyList,
		__iter = (nil :: any) :: (self: any) -> () -> (number?, any),
	})
))

-- What a Distinct or a DistinctBy remembers of the elements it has passed: the position in the
-- source of the first element with each key.
type Memory = {
	index: ScalaKeyIndex.ScalaKeyIndex<any, number>,
	nilPosition: number?,
}

-- The lists that a concatenation has not reached yet, in order
type Following = {
	list: any,
	rest: Following?,
}

--[[
	A lazy list is a chain of cells, and every cell is a list. A cell is computed once its thunk is
	gone: it is then empty when its head is nil, and otherwise holds its first element and the list
	of the others. Until then the thunk computes them: it returns the head and the tail, or nothing
	for an empty list. The empty list is one computed cell, shared by every list that ends.

	A thunk that hands on the head and the tail of another computed list, as the tail of a cons
	does, returns that list as a third value. The cell remembers it as its origin: it then stands for
	the same place as that list, as a Scala list that took over the state of another one does.
]]
local EMPTY: LazyList<any> = table.freeze(setmetatable({}, LazyList)) :: any

local FALLBACK = table.freeze({})

local function returnFallback(): any
	return FALLBACK
end

local function deferred(thunk: () -> (any, any, any)): any
	return setmetatable({ _thunk = thunk }, LazyList)
end

local function computed(head: any, tail: any): any
	return setmetatable({ _head = head, _tail = tail }, LazyList)
end

--[[
	Computes a cell that is not computed yet.

	There is no pcall here, and no mark that a cell is being computed. Reading a list computes the
	lists it was made from, one inside the other, so forcing nests as deep as the lists are stacked.
	It is made of plain calls, which can nest thousands deep, and of nothing that goes through C on
	the way (pcall, metamethods, coroutines), which cannot be relied on to nest that deep. Without a
	pcall a mark could not be taken off again when the thunk errors. So an error leaves the cell as
	it was, for the next read to run the thunk again, and a cell that needs its own value calls
	itself until the stack overflows.

	The thunk may have yielded while another thread computed the cell, or computed the cell itself
	through a longer cycle. Every reader has to see the same head and the same tail, so the state
	that is there first is kept, and the other one is dropped.
]]
local function force(cell: any): ()
	local thunk = cell._thunk
	if thunk == nil then
		return
	end

	local head, tail, origin = thunk()

	if cell._thunk == nil then
		return
	end

	-- The thunk goes, so that whatever it holds can be collected
	cell._thunk = nil
	cell._head = head
	cell._tail = tail
	cell._origin = origin
end

-- The list whose head and tail a computed cell holds: the list it took them over from, or itself
local function originOf(cell: any): any
	local origin = cell._origin
	if origin == nil then
		return cell
	end

	return origin
end

local function isKnownEmpty(cell: any): boolean
	return cell._thunk == nil and cell._head == nil
end

-- A cell holds a head only once it is computed
local function isComputedNonEmpty(cell: any): boolean
	return cell._head ~= nil
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

local function isFinite(value: any): boolean
	return isNumber(value) and value ~= math.huge and value ~= -math.huge
end

local function checkElement(element: any, method: string): ()
	if element == nil then
		error(string.format("[LazyList.%s] - nil cannot be an element", method))
	end
end

local function comparing<T>(ordering: Ordering.Ordering<T>?): (a: T, b: T) -> number
	local resolved: Ordering.Ordering<T> = ordering or Ordering.natural() :: any

	return function(a: T, b: T): number
		return resolved:Compare(a, b)
	end
end

-- The list of the elements of an array from `index` to `size`. The array must not change.
local function fromArray(array: { any }, index: number, size: number): any
	if index > size then
		return EMPTY
	end

	return deferred(function()
		return array[index], fromArray(array, index + 1, size)
	end)
end

--[[
	Returns an iterable argument as a lazy list. Another lazy list is returned as it is, to be read
	lazily. Any other iterable is read now, which errors when it is not iterable, and a plain array
	is copied, because it belongs to the caller, who may change it before the result is read.
]]
local function lazyOf(source: any): any
	if getmetatable(source) == LazyList then
		return source
	end

	local array = ScalaArrayOps.toArray(source)
	local size = #array
	if rawequal(array, source) then
		array = table.move(array, 1, size, 1, table.create(size))
	end

	return fromArray(array, 1, size)
end

-- Returns the cell at a position, computed, or nil when the index is not the position of an element
local function cellAt(list: any, index: number): any
	if not (index >= 1 and index % 1 == 0) then
		return nil
	end

	local cell = list
	for _ = 2, index do
		force(cell)
		if cell._head == nil then
			return nil
		end

		cell = cell._tail
	end

	force(cell)
	if cell._head == nil then
		return nil
	end

	return cell
end

-- Returns every element, computing the whole list
local function elementsOf(list: any): { any }
	local elements = {}
	local count = 0
	local cell = list
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return elements
		end

		count += 1
		elements[count] = head
		cell = cell._tail
	end
end

--[[
	Whether two computed cells stand for the same place of a list: the same cell, or cells that took
	over the head and the tail of the same list. This is how Scala compares the states of two lists.
	Equal heads are not enough, because NaN is not equal to itself.
]]
local function isSamePlace(a: any, b: any): boolean
	return rawequal(originOf(a), originOf(b))
end

--[[
	Returns whether two lists hold equal elements in the same order. Each pair of elements is
	compared once, and the comparison stops where both lists reach the same place, because from
	there on they are the same list.
]]
local function sameElements(first: any, second: any): boolean
	local a, b = first, second
	while not rawequal(a, b) do
		force(a)
		force(b)
		if isSamePlace(a, b) then
			return true
		end

		local x, y = a._head, b._head
		if x == nil or y == nil then
			return x == nil and y == nil
		end

		if x ~= y then
			return false
		end

		a, b = a._tail, b._tail
	end

	return true
end

local function mapped(source: any, f: (any) -> any): any
	return deferred(function()
		force(source)
		local head = source._head
		if head == nil then
			return nil
		end

		local value = f(head)
		if value == nil then
			error("[LazyList.Map] - nil cannot be an element")
		end

		return value, mapped(source._tail, f)
	end)
end

--[[
	The thunks below skip elements in a loop. As in Scala, each one moves its own arguments past what
	it has skipped. It then holds on to nothing it has passed, and after an error the next read goes
	on where the last one stopped, without asking about the skipped elements again. Each read walks
	with locals of its own, so two threads that run the same thunk do not disturb each other.

	The elements of the list that `inner` is the rest of, and then those of the lists that `f` makes
	of the elements of `source`, or of the elements of `source` themselves when there is no `f`.
	Lists that turn out empty are skipped, however many there are. A list that `f` made is kept in
	`inner` before it is read, so that an error in it does not call `f` again on the next read
	(Scala calls `f` again there).
]]
local function flatMapped(source: any, inner: any, f: ((any) -> any)?): any
	return deferred(function()
		local outer = source
		local current = inner
		while true do
			if current then
				force(current)
				local head = current._head
				if head ~= nil then
					return head, flatMapped(outer, current._tail, f)
				end
			end

			force(outer)
			local element = outer._head
			if element == nil then
				return nil
			end

			if f then
				local made = f(element)
				current = lazyOf(made)
			else
				current = lazyOf(element)
			end

			outer = outer._tail
			source, inner = outer, current
		end
	end)
end

-- The elements that pass the predicate when `keep` is true, and those that fail it when it is false
local function filtered(source: any, predicate: (any) -> any, keep: boolean): any
	return deferred(function()
		local cell = source
		while true do
			force(cell)
			local head = cell._head
			if head == nil then
				return nil
			end

			local passed = if predicate(head) then true else false
			cell = cell._tail
			if passed == keep then
				return head, filtered(cell, predicate, keep)
			end

			source = cell
		end
	end)
end

local function collected(source: any, partialFunction: PartialFunction.PartialFunction<any, any>): any
	return deferred(function()
		local cell = source
		while true do
			force(cell)
			local head = cell._head
			if head == nil then
				return nil
			end

			local result: any = partialFunction:ApplyOrElse(head, returnFallback)
			if not rawequal(result, FALLBACK) then
				if result == nil then
					error("[LazyList.Collect] - nil cannot be an element")
				end

				return result, collected(cell._tail, partialFunction)
			end

			cell = cell._tail
			source = cell
		end
	end)
end

-- The first `count` elements. The cell after the last one is not looked at.
local function taken(source: any, count: number): any
	if count <= 0 or isKnownEmpty(source) then
		return EMPTY
	end

	return deferred(function()
		force(source)
		local head = source._head
		if head == nil then
			return nil
		end

		return head, taken(source._tail, count - 1)
	end)
end

local function takenWhile(source: any, predicate: (any) -> any): any
	return deferred(function()
		force(source)
		local head = source._head
		if head == nil or not predicate(head) then
			return nil
		end

		return head, takenWhile(source._tail, predicate)
	end)
end

local function dropped(source: any, count: number): any
	return deferred(function()
		local cell = source
		local remaining = count
		while remaining > 0 do
			force(cell)
			if cell._head == nil then
				return nil
			end

			cell = cell._tail
			remaining -= 1
			source, count = cell, remaining
		end

		force(cell)
		return cell._head, cell._tail, originOf(cell)
	end)
end

local function droppedWhile(source: any, predicate: (any) -> any): any
	return deferred(function()
		local cell = source
		while true do
			force(cell)
			local head = cell._head
			if head == nil or not predicate(head) then
				return head, cell._tail, originOf(cell)
			end

			cell = cell._tail
			source = cell
		end
	end)
end

--[[
	Pairs of elements, until one of the lists ends. The first list is read first, as in Scala, so the
	second one is not read past the end of the first. The first one is not read past the end of the
	second either when that end is known already, as it is for an array.
]]
local function zipped(first: any, second: any): any
	return deferred(function()
		if isKnownEmpty(second) then
			return nil
		end

		force(first)
		local a = first._head
		if a == nil then
			return nil
		end

		force(second)
		local b = second._head
		if b == nil then
			return nil
		end

		return Tuple.new(a, b), zipped(first._tail, second._tail)
	end)
end

-- Pairs of elements, until both lists end. A list that has ended stays on its empty cell.
local function zippedAll(first: any, second: any, thisElement: any, thatElement: any): any
	return deferred(function()
		force(first)
		force(second)

		local a, b = first._head, second._head
		if a == nil and b == nil then
			return nil
		end

		local pair = Tuple.new(if a == nil then thisElement else a, if b == nil then thatElement else b)
		local nextFirst = if a == nil then first else first._tail
		local nextSecond = if b == nil then second else second._tail

		return pair, zippedAll(nextFirst, nextSecond, thisElement, thatElement)
	end)
end

local function zippedWithIndex(source: any, index: number): any
	return deferred(function()
		force(source)
		local head = source._head
		if head == nil then
			return nil
		end

		return Tuple.new(head, index), zippedWithIndex(source._tail, index + 1)
	end)
end

--[[
	The elements of several lists one after the other. `cell` is what is left to read of the
	current list, and `following` holds the lists after it. A list that has been read is not held
	on to, so its cells can be collected while the result is read. The last list goes on as it is,
	so its cells are shared with the result.
]]
local function concatenated(cell: any, following: Following?): any
	return deferred(function()
		local current = cell
		local rest = following
		while true do
			force(current)
			local head = current._head
			if rest == nil then
				return head, current._tail, originOf(current)
			end

			if head ~= nil then
				return head, concatenated(current._tail, rest)
			end

			current = rest.list
			rest = rest.rest
			cell, following = current, rest
		end
	end)
end

-- The results of a scan that come after `accumulator`
local function scanned(source: any, accumulator: any, f: (any, any) -> any): any
	return deferred(function()
		force(source)
		local head = source._head
		if head == nil then
			return nil
		end

		local result = f(accumulator, head)
		if result == nil then
			error("[LazyList.ScanLeft] - nil cannot be an element")
		end

		return result, scanned(source._tail, result, f)
	end)
end

--[[
	Whether the element at `position` of the source is the first one with its key. A key is
	remembered with the position of its first element. A cell whose computation runs again, after
	an error or in another thread, finds the position it remembered, and passes the same element.
	NaN is not equal to anything, so it is never a duplicate.
]]
local function isFirstOfKey(memory: Memory, key: any, position: number): boolean
	if key == nil then
		local first = memory.nilPosition
		if first == nil then
			memory.nilPosition = position
			return true
		end

		return first == position
	end

	if key ~= key then
		return true
	end

	local first = memory.index:GetOrSet(key, position)
	return first == position
end

local function distinctFrom(source: any, position: number, memory: Memory, f: ((any) -> any)?): any
	return deferred(function()
		local cell = source
		local index = position
		while true do
			force(cell)
			local head = cell._head
			if head == nil then
				return nil
			end

			local key = if f then f(head) else head
			if isFirstOfKey(memory, key, index) then
				return head, distinctFrom(cell._tail, index + 1, memory, f)
			end

			cell = cell._tail
			index += 1
			source, position = cell, index
		end
	end)
end

local function tapped(source: any, f: (any) -> ()): any
	return deferred(function()
		force(source)
		local head = source._head
		if head == nil then
			return nil
		end

		f(head)
		return head, tapped(source._tail, f)
	end)
end

local function counting(start: number, step: number, index: number): any
	return deferred(function()
		-- The first element is the start itself: an infinite step times 0 would be NaN
		local value = if index == 0 then start else start + index * step

		return value, counting(start, step, index + 1)
	end)
end

-- The elements that come after `previous`
local function iterated(previous: any, f: (any) -> any): any
	return deferred(function()
		local value = f(previous)
		if value == nil then
			error("[LazyList.iterate] - nil cannot be an element")
		end

		return value, iterated(value, f)
	end)
end

local function continued(thunk: () -> any): any
	return deferred(function()
		local value = thunk()
		if value == nil then
			error("[LazyList.continually] - nil cannot be an element")
		end

		return value, continued(thunk)
	end)
end

local function repeated(element: any, count: number): any
	if count <= 0 then
		return EMPTY
	end

	return deferred(function()
		return element, repeated(element, count - 1)
	end)
end

local function tabulated(f: (number) -> any, index: number, count: number): any
	if index > count then
		return EMPTY
	end

	return deferred(function()
		local value = f(index)
		if value == nil then
			error("[LazyList.tabulate] - nil cannot be an element")
		end

		return value, tabulated(f, index + 1, count)
	end)
end

-- The elements from position `index` on, counted from 0. Each is computed by multiplication, so
-- that a fraction does not drift as repeated additions would.
local function ranged(start: number, stop: number, step: number, index: number): any
	local value = start + index * step
	if if step > 0 then value >= stop else value <= stop then
		return EMPTY
	end

	return deferred(function()
		return value, ranged(start, stop, step, index + 1)
	end)
end

local function unfolded(state: any, f: (any) -> (any, any)): any
	return deferred(function()
		local element, nextState = f(state)
		if element == nil then
			return nil
		end

		return element, unfolded(nextState, f)
	end)
end

--[=[
	Returns the empty lazy list. Every call returns the same object, and so does every method whose
	result is known to be empty without computing anything.

	```lua
	print(LazyList.empty()) --> LazyList()
	print(LazyList.empty():IsEmpty()) --> true
	```

	@return LazyList<T>
]=]
function LazyList.empty<T>(): LazyList<T>
	return EMPTY
end

--[=[
	Constructs a list from its first element and a function that returns the rest of the list. The
	function runs once, when the rest is first read, and must return a lazy list. This is Scala's
	`head #:: tail`, and it is how a list is defined by recursion.

	```lua
	local calls = 0
	local list = LazyList.cons(1, function()
		calls += 1
		return LazyList.of(2, 3)
	end)

	print(list, calls) --> LazyList(1, <not computed>) 0
	print(list:Apply(2), calls) --> 2 1
	print(list:Force(), calls) --> LazyList(1, 2, 3) 1
	```

	The function may return the list it is part of, which makes an infinite list that repeats
	itself.

	```lua
	local ones: LazyList.LazyList<number>
	ones = LazyList.cons(1, function()
		return ones
	end)

	print(ones:Take(3):MkString(", ")) --> 1, 1, 1
	```

	Errors when the head is `nil`. Reading the rest of the list errors with `Bad tail result` when
	the function returns something that is not a lazy list, and the next read calls the function
	again. An error raised while the list that the function returned is computed does not call
	the function again: the next read goes on computing that list.

	@param head T -- The first element
	@param tail () -> LazyList<T> -- Returns the other elements
	@return LazyList<T>
]=]
function LazyList.cons<T>(head: T, tail: () -> LazyList<T>): LazyList<T>
	assert(type(tail) == "function", "Bad tail")
	checkElement(head, "cons")

	-- The list the function returned is kept until it is computed: when computing it errors, the
	-- next read computes it again without calling the function again
	local rest: any = nil

	return computed(
		head,
		deferred(function()
			if rest == nil then
				local list: any = tail()
				assert(getmetatable(list) == LazyList, "Bad tail result")
				rest = list
			end

			force(rest)
			return rest._head, rest._tail, originOf(rest)
		end)
	)
end

--[=[
	Constructs a lazy list of the values given.

	```lua
	local list = LazyList.of(1, 2, 3)

	print(list:MkString(", ")) --> 1, 2, 3
	print(LazyList.of()) --> LazyList()
	```

	Errors when one of the values is `nil`.

	@param ... T -- The elements
	@return LazyList<T>
]=]
function LazyList.of<T>(...: T): LazyList<T>
	local count = select("#", ...)
	local elements = { ... }
	for index = 1, count do
		if elements[index] == nil then
			error("[LazyList.of] - nil cannot be an element")
		end
	end

	return fromArray(elements, 1, count)
end

--[=[
	Constructs a lazy list in one of two ways, as Scala's two `LazyList.from` do.

	Given a number, returns the infinite list of the numbers that start there and go up by `step`,
	which is 1 when it is not given and may be 0 or negative. The element at position `i + 1` is
	`source + i * step`, computed by multiplication, so a fraction does not drift.

	```lua
	print(LazyList.from(1):Take(4):MkString(", ")) --> 1, 2, 3, 4
	print(LazyList.from(10, -2.5):Take(4):MkString(", ")) --> 10, 7.5, 5, 2.5
	```

	Given any iterable (see [ScalaArrayOps.isIterable]), returns a lazy list of its elements. A lazy
	list is returned as it is, without computing anything. Anything else is read at once and copied,
	so changing an array afterwards does not change the list.

	```lua
	local names = { "Ana", "Bo" }
	local list = LazyList.from(names)
	names[1] = "Cy"

	print(list:MkString(", ")) --> Ana, Bo
	print(LazyList.from(Option.some(5)):MkString()) --> 5
	```

	Errors with `Bad source` for NaN and with `Bad step` for a step that is NaN, that is not a
	number, or that is given with an iterable. Errors when the source is not iterable, and when an
	array has a hole.

	@param source IterableOnce<T> | number -- The first number, or the elements
	@param step number? -- What each number adds to the one before. Defaults to 1
	@return LazyList<T>
]=]
function LazyList.from<T>(source: any, step: number?): LazyList<T>
	if type(source) == "number" then
		assert(source == source, "Bad source")
		assert(step == nil or isNumber(step), "Bad step")

		return counting(source, step or 1, 0)
	end

	assert(step == nil, "Bad step")

	if getmetatable(source) == LazyList then
		return source
	end

	local elements = ScalaArrayOps.copyOf(source)

	return fromArray(elements, 1, #elements)
end

--[=[
	Returns the infinite list of `start`, `f(start)`, `f(f(start))` and so on. `f` is called once
	for every element after the first, when that element is first read.

	```lua
	local powersOfTwo = LazyList.iterate(1, function(value: number)
		return value * 2
	end)

	print(powersOfTwo:Take(6):MkString(", ")) --> 1, 2, 4, 8, 16, 32
	```

	Errors when `start` is `nil`, and when an element is read for which `f` returns `nil`.

	:::info
	[List.iterate] and [IArray.iterate] take a length as their second argument. This one has none,
	because a lazy list can go on forever, as Scala's `LazyList.iterate(start)(f)` does. Write
	`LazyList.iterate(start, f):Take(length)` for the first `length` elements.
	:::

	@param start T -- The first element
	@param f (value: T) -> T -- Returns the element after the one it is given
	@return LazyList<T>
]=]
function LazyList.iterate<T>(start: T, f: (value: T) -> T): LazyList<T>
	assert(type(f) == "function", "Bad f")
	checkElement(start, "iterate")

	return deferred(function()
		return start, iterated(start, f)
	end)
end

--[=[
	Returns the infinite list of the values that the thunk returns. The thunk is called once for
	every element, when that element is first read, and the element is remembered.

	```lua
	local made = 0
	local ids = LazyList.continually(function()
		made += 1
		return "id" .. made
	end)

	print(ids:Take(3):MkString(", ")) --> id1, id2, id3
	print(ids:Take(3):MkString(", "), made) --> id1, id2, id3 3
	```

	Reading an element for which the thunk returns `nil` errors.

	@param thunk () -> T -- Returns the next element
	@return LazyList<T>
]=]
function LazyList.continually<T>(thunk: () -> T): LazyList<T>
	assert(type(thunk) == "function", "Bad thunk")

	return continued(thunk)
end

--[=[
	Returns a list that holds `element` `count` times. A count below 1 gives the empty list, and a
	fraction is rounded down.

	```lua
	print(LazyList.fill(3, "x"):MkString(", ")) --> x, x, x
	```

	Errors when the count is NaN or `math.huge` (use [LazyList.continually] for a list without an
	end), and when `element` is `nil`, even for a count of 0.

	:::info
	Scala's `fill` takes the element by name, and computes it when each position is first read.
	Here the element is a value, and every position holds that same value. Use [LazyList.tabulate],
	or `LazyList.continually(make):Take(count)`, to compute one for each position.
	:::

	@param count number
	@param element T
	@return LazyList<T>
]=]
function LazyList.fill<T>(count: number, element: T): LazyList<T>
	assert(isNumber(count) and count < math.huge, "Bad count")
	checkElement(element, "fill")

	return repeated(element, math.floor(count))
end

--[=[
	Returns a list of `count` elements, in which the element at each position is what `f` returns
	for that position. `f` is called once for each position, when its element is first read. A count
	below 1 gives the empty list, and a fraction is rounded down.

	```lua
	local squares = LazyList.tabulate(5, function(index: number)
		return index * index
	end)

	print(squares:MkString(", ")) --> 1, 4, 9, 16, 25
	```

	Errors when the count is NaN or `math.huge`, and when an element is read for which `f` returns
	`nil`.

	@param count number
	@param f (index: number) -> T -- Returns the element at a position, which starts at 1
	@return LazyList<T>
]=]
function LazyList.tabulate<T>(count: number, f: (index: number) -> T): LazyList<T>
	assert(isNumber(count) and count < math.huge, "Bad count")
	assert(type(f) == "function", "Bad f")

	return tabulated(f, 1, math.floor(count))
end

--[=[
	Returns the numbers from `start` up to `stop`, without `stop`, going up by `step`. A negative
	step counts down, and the list then ends before it gets to `stop`. The element at position
	`i + 1` is `start + i * step`, computed by multiplication, so a fraction does not drift.

	```lua
	print(LazyList.range(1, 5):MkString(", ")) --> 1, 2, 3, 4
	print(LazyList.range(10, 0, -3):MkString(", ")) --> 10, 7, 4, 1
	print(LazyList.range(5, 1)) --> LazyList()
	```

	Errors with `Bad start`, `Bad stop` or `Bad step` for a value that is not a finite number, and
	for a step of 0.

	@param start number -- The first number
	@param stop number -- Where the numbers end, which is not included
	@param step number? -- What each number adds to the one before. Defaults to 1
	@return LazyList<number>
]=]
function LazyList.range(start: number, stop: number, step: number?): LazyList<number>
	assert(isFinite(start), "Bad start")
	assert(isFinite(stop), "Bad stop")
	assert(step == nil or (isFinite(step) and step ~= 0), "Bad step")

	return ranged(start, stop, step or 1, 0)
end

--[=[
	Builds a list from a state. `f` is given the state and returns the next element and the next
	state, or `nil` to end the list. It starts with `initial`, which may be any value, `nil` too,
	and it is called once for each element, when that element is first read.

	```lua
	local countdown = LazyList.unfold(3, function(n: number)
		if n == 0 then
			return nil, nil
		end

		return n, n - 1
	end)

	print(countdown:MkString(", ")) --> 3, 2, 1
	```

	An `f` that never returns `nil` makes an infinite list.

	@param initial S -- The first state
	@param f (state: S) -> (T?, S?) -- Returns the next element and the next state, or nil to end the list
	@return LazyList<T>
]=]
function LazyList.unfold<T, S>(initial: S, f: (state: S) -> (T?, S?)): LazyList<T>
	assert(type(f) == "function", "Bad f")

	return unfolded(initial, f)
end

--[=[
	Returns a lazy list of the elements of every iterable given, one after the other. Lazy lists
	among them are read lazily, and not further than the result is read. Anything else is read at
	once, and arrays are copied.

	```lua
	print(LazyList.concat({ 1, 2 }, LazyList.of(3), Option.some(4)):MkString(", ")) --> 1, 2, 3, 4

	local evens = LazyList.from(2, 2)
	print(LazyList.concat({ 0 }, evens):Take(4):MkString(", ")) --> 0, 2, 4, 6
	```

	Errors when one of the arguments is not iterable, `nil` included.

	@param ... IterableOnce<T> -- The iterables
	@return LazyList<T>
]=]
function LazyList.concat<T>(...: any): LazyList<T>
	local count = select("#", ...)
	local arguments = { ... }

	local lists = table.create(count)
	local kept = 0
	for index = 1, count do
		local list = lazyOf(arguments[index])
		if not isKnownEmpty(list) then
			kept += 1
			lists[kept] = list
		end
	end

	if kept == 0 then
		return EMPTY
	elseif kept == 1 then
		return lists[1]
	end

	local following: Following? = nil
	for index = kept, 2, -1 do
		following = { list = lists[index], rest = following }
	end

	return concatenated(lists[1], following)
end

--[=[
	Returns whether a value is a lazy list.

	```lua
	print(LazyList.isLazyList(LazyList.of(1))) --> true
	print(LazyList.isLazyList({ 1 })) --> false
	```

	@param value any
	@return boolean
]=]
function LazyList.isLazyList(value: any): boolean
	return DuckTypeUtils.isImplementation(LazyList, value)
end

--[=[
	Returns a list of the results of applying `f` to every element. `f` is called once for each
	element, when that element of the result is first read.

	```lua
	local names = LazyList.of("ana", "bo"):Map(string.upper)

	print(names:MkString(", ")) --> ANA, BO
	```

	Reading an element for which `f` returns `nil` errors.

	@param f (value: T) -> U
	@return LazyList<U>
]=]
function LazyList.Map<T, U>(self: LazyList<T>, f: (value: T) -> U): LazyList<U>
	assert(type(f) == "function", "Bad f")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return mapped(self, f)
end

--[=[
	Applies `f` to every element and returns a list of the elements of the iterables it returns,
	one after the other. A lazy list that `f` returns is read lazily, and not further than the result
	is read. Anything else it returns is read when `f` is called. Iterables that turn out to be empty
	are skipped, however many follow each other.

	```lua
	local withNegatives = LazyList.from(1):FlatMap(function(n: number)
		return { n, -n }
	end)

	print(withNegatives:Take(5):MkString(", ")) --> 1, -1, 2, -2, 3
	```

	Reading an element errors when `f` returns something that is not iterable for an element that
	this has to read to get there. When a lazy list that `f` returned errors as it is computed, the
	next read goes on with that list without calling `f` again.

	@param f (value: T) -> IterableOnce<U> -- Returns an array, a lazy list or any other iterable
	@return LazyList<U>
]=]
function LazyList.FlatMap<T, U>(self: LazyList<T>, f: (value: T) -> any): LazyList<U>
	assert(type(f) == "function", "Bad f")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return flatMapped(self, nil, f)
end

--[=[
	Returns a list of the elements of the elements, which must be iterable, one after the other.
	Lazy lists among them are read lazily, and not further than the result is read.

	```lua
	local nested = LazyList.of({ 1, 2 }, {}, { 3 })

	print(nested:Flatten():MkString(", ")) --> 1, 2, 3

	local triangle = LazyList.from(1):Map(function(n: number)
		return LazyList.fill(n, n)
	end)

	print(triangle:Flatten():Take(6):MkString(", ")) --> 1, 2, 2, 3, 3, 3
	```

	Reading an element errors when an element that this has to read to get there is not iterable.

	@return LazyList<T>
]=]
function LazyList.Flatten<T>(self: LazyList<any>): LazyList<T>
	if isKnownEmpty(self) then
		return EMPTY
	end

	return flatMapped(self, nil, nil)
end

--[=[
	Returns a list of the elements that pass the predicate. Finding the next element that passes
	calls the predicate for every element on the way, once each, and runs in a loop however many fail.

	```lua
	local evens = LazyList.from(1):Filter(function(n: number)
		return n % 2 == 0
	end)

	print(evens:Take(3):MkString(", ")) --> 2, 4, 6
	```

	:::warning
	When no element after some point passes, reading past the last one that does never returns for
	an infinite list.
	:::

	@param predicate (value: T) -> boolean
	@return LazyList<T>
]=]
function LazyList.Filter<T>(self: LazyList<T>, predicate: (value: T) -> boolean): LazyList<T>
	assert(type(predicate) == "function", "Bad predicate")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return filtered(self, predicate, true)
end

--[=[
	Returns a list of the elements that fail the predicate.

	```lua
	local odds = LazyList.from(1):FilterNot(function(n: number)
		return n % 2 == 0
	end)

	print(odds:Take(3):MkString(", ")) --> 1, 3, 5
	```

	@param predicate (value: T) -> boolean
	@return LazyList<T>
]=]
function LazyList.FilterNot<T>(self: LazyList<T>, predicate: (value: T) -> boolean): LazyList<T>
	assert(type(predicate) == "function", "Bad predicate")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return filtered(self, predicate, false)
end

--[=[
	The same as [LazyList.Filter]. This is what a guard in a [For] comprehension calls. Scala's
	separate `withFilter` view is not ported.

	@param predicate (value: T) -> boolean
	@return LazyList<T>
]=]
function LazyList.WithFilter<T>(self: LazyList<T>, predicate: (value: T) -> boolean): LazyList<T>
	return LazyList.Filter(self, predicate)
end

--[=[
	Filters and maps in one pass: returns a list of the results of the partial function for the
	elements it is defined for, and leaves the other elements out. The partial function is asked
	once per element.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(LazyList.from(1):Collect(half):Take(3):MkString(", ")) --> 1, 2, 3
	```

	Reading an element for which the partial function returns `nil` errors.

	@param partialFunction PartialFunction<T, U>
	@return LazyList<U>
]=]
function LazyList.Collect<T, U>(self: LazyList<T>, partialFunction: PartialFunction.PartialFunction<T, U>): LazyList<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return collected(self, partialFunction)
end

--[=[
	Returns a list of the first `n` elements, or of all of them when there are fewer. The result is
	finite even when this list is not. Reading it to the end reads this list as far as the `n`th
	element and no further.

	```lua
	print(LazyList.from(1):Take(3):MkString(", ")) --> 1, 2, 3
	print(LazyList.of(1, 2):Take(5):MkString(", ")) --> 1, 2
	```

	A count of 0 or less gives the empty list, a fraction is rounded down, and `math.huge` gives the
	whole list.

	@param n number
	@return LazyList<T>
]=]
function LazyList.Take<T>(self: LazyList<T>, n: number): LazyList<T>
	assert(isNumber(n), "Bad n")

	if n == math.huge then
		return self
	end

	return taken(self, math.floor(n))
end

--[=[
	Returns a list of the elements from the start up to the first one that fails the predicate.

	```lua
	local small = LazyList.from(1):TakeWhile(function(n: number)
		return n * n < 30
	end)

	print(small:MkString(", ")) --> 1, 2, 3, 4, 5
	```

	@param predicate (value: T) -> boolean
	@return LazyList<T>
]=]
function LazyList.TakeWhile<T>(self: LazyList<T>, predicate: (value: T) -> boolean): LazyList<T>
	assert(type(predicate) == "function", "Bad predicate")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return takenWhile(self, predicate)
end

--[=[
	Returns the list without its first `n` elements. The elements are skipped in a loop when the
	result is first read. A count of 0 or less drops nothing, and a fraction is rounded down.

	```lua
	print(LazyList.from(1):Drop(100000):Head()) --> 100001
	print(LazyList.of(1, 2):Drop(5)) --> LazyList(<not computed>)
	```

	:::warning
	Reading the result of `Drop(math.huge)` never returns for an infinite list.
	:::

	@param n number
	@return LazyList<T>
]=]
function LazyList.Drop<T>(self: LazyList<T>, n: number): LazyList<T>
	assert(isNumber(n), "Bad n")

	local count = math.floor(n)
	if count <= 0 then
		return self
	end

	if isKnownEmpty(self) then
		return EMPTY
	end

	return dropped(self, count)
end

--[=[
	Returns the list from the first element that fails the predicate to the end.

	```lua
	local rest = LazyList.from(1):DropWhile(function(n: number)
		return n < 10
	end)

	print(rest:Take(3):MkString(", ")) --> 10, 11, 12
	```

	@param predicate (value: T) -> boolean
	@return LazyList<T>
]=]
function LazyList.DropWhile<T>(self: LazyList<T>, predicate: (value: T) -> boolean): LazyList<T>
	assert(type(predicate) == "function", "Bad predicate")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return droppedWhile(self, predicate)
end

--[=[
	Returns a list of the elements from position `from` to position `to`, both included, as
	`string.sub` does for the characters of a string. A range that reaches past either end stops
	there, and the result is empty when `from` is greater than `to`. Fractions are rounded down.

	```lua
	print(LazyList.from(1):Slice(3, 5):MkString(", ")) --> 3, 4, 5
	print(LazyList.of("a", "b", "c"):Slice(0, 99):MkString(", ")) --> a, b, c
	```

	:::info
	Scala's `slice(from, until)` counts from 0 and leaves out `until`. `slice(1, 3)` in Scala is
	`Slice(2, 3)` here.
	:::

	@param from number -- The position of the first element to include
	@param to number -- The position of the last element to include
	@return LazyList<T>
]=]
function LazyList.Slice<T>(self: LazyList<T>, from: number, to: number): LazyList<T>
	assert(isNumber(from), "Bad from")
	assert(isNumber(to), "Bad to")

	local first = math.max(math.floor(from), 1)
	local last = math.floor(to)

	-- No element is at an infinite position, and skipping that many would never end
	if first > last or first == math.huge or isKnownEmpty(self) then
		return EMPTY
	end

	local rest = if first > 1 then dropped(self, first - 1) else self
	if last == math.huge then
		return rest
	end

	return taken(rest, last - first + 1)
end

--[=[
	Pairs the elements of this list and of `other` by position, in [Tuple]s, until one of the two
	ends. A lazy list is read lazily, and not further than the result is read. Any other iterable is
	read at once, and an array is copied.

	```lua
	local ranked = LazyList.from(1):Zip({ "gold", "silver", "bronze" })

	print(ranked:MkString(", ")) --> (1, gold), (2, silver), (3, bronze)
	```

	This list is read first, so `other` is never read past the end of this list. This list is not
	read past the end of `other` either when that end is known already, as the end of an array is.

	@param other IterableOnce<U>
	@return LazyList<Tuple<T, U>>
]=]
function LazyList.Zip<T, U>(self: LazyList<T>, other: any): LazyList<Tuple.Tuple<T, U>>
	local that = lazyOf(other)

	if isKnownEmpty(self) or isKnownEmpty(that) then
		return EMPTY
	end

	return zipped(self, that)
end

--[=[
	Pairs every element with its position, which starts at 1, in [Tuple]s.

	```lua
	print(LazyList.of("a", "b"):ZipWithIndex():MkString(", ")) --> (a, 1), (b, 2)
	```

	@return LazyList<Tuple<T, number>>
]=]
function LazyList.ZipWithIndex<T>(self: LazyList<T>): LazyList<Tuple.Tuple<T, number>>
	if isKnownEmpty(self) then
		return EMPTY
	end

	return zippedWithIndex(self, 1)
end

--[=[
	Pairs the elements of this list and of `other` by position, like [LazyList.Zip], but goes on
	to the end of the longer one. `thisElement` stands in for the elements this list lacks, and
	`thatElement` for those `other` lacks. `other` is read as [LazyList.Zip] reads it.

	```lua
	local zipped = LazyList.of(1, 2, 3):ZipAll({ "a" }, 0, "-")

	print(zipped:MkString(", ")) --> (1, a), (2, -), (3, -)
	```

	Errors when `thisElement` or `thatElement` is `nil`, also when it turns out not to be needed.

	@param other IterableOnce<U>
	@param thisElement T -- Used where this list is shorter
	@param thatElement U -- Used where `other` is shorter
	@return LazyList<Tuple<T, U>>
]=]
function LazyList.ZipAll<T, U>(self: LazyList<T>, other: any, thisElement: T, thatElement: U): LazyList<Tuple.Tuple<T, U>>
	if thisElement == nil or thatElement == nil then
		error("[LazyList.ZipAll] - nil cannot be an element")
	end

	local that = lazyOf(other)
	if isKnownEmpty(self) and isKnownEmpty(that) then
		return EMPTY
	end

	return zippedAll(self, that, thisElement, thatElement)
end

--[=[
	Returns the list with `element` in front. This takes constant time, computes nothing, and the
	result shares every cell of this list.

	```lua
	print(LazyList.of(2, 3):Prepended(1):MkString(", ")) --> 1, 2, 3
	```

	Errors when `element` is `nil`.

	@param element T
	@return LazyList<T>
]=]
function LazyList.Prepended<T>(self: LazyList<T>, element: T): LazyList<T>
	checkElement(element, "Prepended")

	return computed(element, self)
end

--[=[
	Returns the list with the elements of `source` in front. A lazy list is read lazily, and not
	further than the result is read. Any other iterable is read at once, and an array is copied.

	```lua
	print(LazyList.of(3, 4):PrependedAll({ 1, 2 }):MkString(", ")) --> 1, 2, 3, 4
	```

	@param source IterableOnce<T>
	@return LazyList<T>
]=]
function LazyList.PrependedAll<T>(self: LazyList<T>, source: any): LazyList<T>
	local front = lazyOf(source)

	if isKnownEmpty(front) then
		return self
	elseif isKnownEmpty(self) then
		return front
	end

	return concatenated(front, { list = self })
end

--[=[
	Returns the list with `element` at the end. Nothing is computed until the result is read.

	```lua
	print(LazyList.of(1, 2):Appended(3):MkString(", ")) --> 1, 2, 3
	```

	Errors when `element` is `nil`.

	:::tip
	The element can only be reached by reading the whole list. Each call stacks one more step on
	top of the list, so do not build a long list with `Appended` in a loop: use [LazyList.from] or
	[LazyList.concat].
	:::

	@param element T
	@return LazyList<T>
]=]
function LazyList.Appended<T>(self: LazyList<T>, element: T): LazyList<T>
	checkElement(element, "Appended")

	local last = computed(element, EMPTY)
	if isKnownEmpty(self) then
		return last
	end

	return concatenated(self, { list = last })
end

--[=[
	Returns the list with the elements of `source` at the end. A lazy list is read lazily, and only
	once this list has ended. Any other iterable is read at once, and an array is copied.

	```lua
	print(LazyList.of(1, 2):AppendedAll({ 3, 4 }):MkString(", ")) --> 1, 2, 3, 4
	```

	@param source IterableOnce<T>
	@return LazyList<T>
]=]
function LazyList.AppendedAll<T>(self: LazyList<T>, source: any): LazyList<T>
	local back = lazyOf(source)

	if isKnownEmpty(back) then
		return self
	elseif isKnownEmpty(self) then
		return back
	end

	return concatenated(self, { list = back })
end

--[=[
	The same as [LazyList.AppendedAll]. This is Scala's `++`.

	```lua
	local list = LazyList.of(1):Concat(LazyList.from(10))

	print(list:Take(3):MkString(", ")) --> 1, 10, 11
	```

	@param source IterableOnce<T>
	@return LazyList<T>
]=]
function LazyList.Concat<T>(self: LazyList<T>, source: any): LazyList<T>
	return LazyList.AppendedAll(self, source)
end

--[=[
	Folds from the left like [LazyList.FoldLeft], and returns a list of every intermediate result,
	which starts with `zero` and is one element longer than this list. `f` is called once for each
	element of the result after the first, when that element is first read, so it works on an
	infinite list.

	```lua
	local runningTotals = LazyList.from(1):ScanLeft(0, function(total: number, n: number)
		return total + n
	end)

	print(runningTotals:Take(5):MkString(", ")) --> 0, 1, 3, 6, 10
	```

	Unlike in a fold, `zero` and the results of `f` become elements, so they cannot be `nil`:
	`zero` errors at once, and a result when it is read.

	@param zero U
	@param f (accumulator: U, value: T) -> U
	@return LazyList<U>
]=]
function LazyList.ScanLeft<T, U>(self: LazyList<T>, zero: U, f: (accumulator: U, value: T) -> U): LazyList<U>
	assert(type(f) == "function", "Bad f")
	checkElement(zero, "ScanLeft")

	return deferred(function()
		return zero, scanned(self, zero, f)
	end)
end

--[=[
	Returns a list without duplicates: of several equal elements only the first is kept. The result
	remembers the elements it has passed, and finding the next new one runs in a loop however many
	duplicates come first. NaN is not equal to itself, so every NaN is kept. An element that a
	different object can be equal to (a [Tuple], an [Option], an instance of a case class, another
	collection) is compared one by one with the such elements already passed, so reading `n` of
	them takes time proportional to the square of `n`.

	```lua
	local list = LazyList.of(1, 2, 1, 3, 2):Distinct()

	print(list:MkString(", ")) --> 1, 2, 3
	```

	:::warning
	When no new element comes after some point, reading past the last new one never returns for an
	infinite list. The elements passed are remembered for as long as the result is referenced.
	:::

	@return LazyList<T>
]=]
function LazyList.Distinct<T>(self: LazyList<T>): LazyList<T>
	if isKnownEmpty(self) then
		return EMPTY
	end

	return distinctFrom(self, 1, { index = ScalaKeyIndex.new(), nilPosition = nil }, nil)
end

--[=[
	Returns a list in which no two elements give the same result for `f`: of several such elements
	only the first is kept. `f` is called once for each element that is read. A result of `nil` is
	compared like any other, and a result of NaN is not equal to itself, so every element that gives
	NaN is kept. A result that a different object can be equal to (a [Tuple], an [Option], an
	instance of a case class, another collection) is compared one by one with the such results
	already passed, so reading `n` elements that give them takes time proportional to the square of
	`n`.

	```lua
	local words = LazyList.of("apple", "avocado", "banana", "blueberry", "cherry")
	local oneOfEachLetter = words:DistinctBy(function(word: string)
		return string.sub(word, 1, 1)
	end)

	print(oneOfEachLetter:MkString(", ")) --> apple, banana, cherry
	```

	@param f (value: T) -> K -- Returns what to compare the element by
	@return LazyList<T>
]=]
function LazyList.DistinctBy<T, K>(self: LazyList<T>, f: (value: T) -> K): LazyList<T>
	assert(type(f) == "function", "Bad f")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return distinctFrom(self, 1, { index = ScalaKeyIndex.new(), nilPosition = nil }, f)
end

--[=[
	Returns a list of the same elements that calls `f` with each element when that element is first
	read. Use it to watch what a chain of lazy steps computes.

	```lua
	local list = LazyList.of(1, 2, 3):TapEach(function(n: number)
		print("computed", n)
	end)

	print(list:Head())
	--> computed 1
	--> 1
	print(list:Take(2):MkString(", "))
	--> computed 2
	--> 1, 2
	```

	@param f (value: T) -> ()
	@return LazyList<T>
]=]
function LazyList.TapEach<T>(self: LazyList<T>, f: (value: T) -> ()): LazyList<T>
	assert(type(f) == "function", "Bad f")

	if isKnownEmpty(self) then
		return EMPTY
	end

	return tapped(self, f)
end

--[=[
	Returns the list without its first element. This computes the first element, but nothing after
	it. Every call returns the same object. Errors when the list is empty.

	```lua
	print(LazyList.of(1, 2, 3):Tail():MkString(", ")) --> 2, 3
	LazyList.empty():Tail() --> error: [LazyList.Tail] - tail of empty LazyList
	```

	@return LazyList<T>
]=]
function LazyList.Tail<T>(self: LazyList<T>): LazyList<T>
	force(self)
	if self._head == nil then
		error("[LazyList.Tail] - tail of empty LazyList")
	end

	return self._tail
end

--[=[
	Returns true when the list has no elements. This computes the first element, and nothing after
	it.

	```lua
	print(LazyList.empty():IsEmpty()) --> true
	print(LazyList.from(1):IsEmpty()) --> false
	```

	@return boolean
]=]
function LazyList.IsEmpty<T>(self: LazyList<T>): boolean
	force(self)

	return self._head == nil
end

--[=[
	Returns true when the list has at least one element. This computes the first element, and
	nothing after it.

	```lua
	print(LazyList.of(1):NonEmpty()) --> true
	```

	@return boolean
]=]
function LazyList.NonEmpty<T>(self: LazyList<T>): boolean
	force(self)

	return self._head ~= nil
end

--[=[
	Returns the first element. This computes the first element, and nothing after it. Errors when
	the list is empty.

	```lua
	print(LazyList.from(7):Head()) --> 7
	LazyList.empty():Head() --> error: [LazyList.Head] - head of empty LazyList
	```

	@return T
]=]
function LazyList.Head<T>(self: LazyList<T>): T
	force(self)

	local head = self._head
	if head == nil then
		error("[LazyList.Head] - head of empty LazyList")
	end

	return head
end

--[=[
	Returns a `Some` holding the first element, or `None` when the list is empty.

	```lua
	print(LazyList.of(1, 2):HeadOption()) --> Some(1)
	print(LazyList.empty():HeadOption()) --> None
	```

	@return Option<T>
]=]
function LazyList.HeadOption<T>(self: LazyList<T>): Option.Option<T>
	force(self)

	local head = self._head
	if head == nil then
		return Option.none()
	end

	return Option.some(head)
end

--[=[
	Returns the element at a position, which starts at 1. This computes the elements up to that
	position and no further, in a loop. This is Scala's `lazyList(index)`.

	```lua
	local squares = LazyList.from(1):Map(function(n: number)
		return n * n
	end)

	print(squares:Apply(4)) --> 16
	LazyList.of(1, 2):Apply(3) --> error: [LazyList.Apply] - index out of bounds: 3
	```

	Errors when the index is not the position of an element: below 1, past the end, a fraction,
	NaN or infinite.

	@param index number
	@return T
]=]
function LazyList.Apply<T>(self: LazyList<T>, index: number): T
	assert(type(index) == "number", "Bad index")

	local cell = cellAt(self, index)
	if cell == nil then
		error(string.format("[LazyList.Apply] - index out of bounds: %s", tostring(index)))
	end

	return cell._head
end

--[=[
	Returns a `Some` holding the element at a position, or `None` when there is no element there.
	This computes the elements up to that position and no further. It never errors for a number.

	```lua
	print(LazyList.of("a", "b"):Lift(2)) --> Some(b)
	print(LazyList.of("a", "b"):Lift(3)) --> None
	```

	@param index number
	@return Option<T>
]=]
function LazyList.Lift<T>(self: LazyList<T>, index: number): Option.Option<T>
	assert(type(index) == "number", "Bad index")

	local cell = cellAt(self, index)
	if cell == nil then
		return Option.none()
	end

	return Option.some(cell._head)
end

--[=[
	Returns true when there is an element at a position. This computes the elements up to that
	position and no further. It never errors for a number.

	```lua
	print(LazyList.of("a", "b"):IsDefinedAt(2)) --> true
	print(LazyList.of("a", "b"):IsDefinedAt(0)) --> false
	```

	@param index number
	@return boolean
]=]
function LazyList.IsDefinedAt<T>(self: LazyList<T>, index: number): boolean
	assert(type(index) == "number", "Bad index")

	return cellAt(self, index) ~= nil
end

--[=[
	Returns a `Some` holding the first element that passes the predicate, or `None` when none does.
	This computes the elements up to the one found.

	```lua
	local cube = LazyList.from(1):Map(function(n: number)
		return n * n * n
	end):Find(function(value: number)
		return value > 100
	end)

	print(cube) --> Some(125)
	```

	:::warning
	Never returns for an infinite list in which no element passes.
	:::

	@param predicate (value: T) -> boolean
	@return Option<T>
]=]
function LazyList.Find<T>(self: LazyList<T>, predicate: (value: T) -> boolean): Option.Option<T>
	assert(type(predicate) == "function", "Bad predicate")

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return Option.none()
		end

		if predicate(head) then
			return Option.some(head)
		end

		cell = cell._tail
	end
end

--[=[
	Returns true when at least one element passes the predicate. This computes the elements up to
	the first one that does.

	```lua
	print(LazyList.from(1):Exists(function(n: number)
		return n > 10
	end)) --> true
	```

	:::warning
	Never returns for an infinite list in which no element passes.
	:::

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function LazyList.Exists<T>(self: LazyList<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return false
		end

		if predicate(head) then
			return true
		end

		cell = cell._tail
	end
end

--[=[
	Returns true when every element passes the predicate, which is also the case for an empty list.
	This computes the elements up to the first one that fails.

	```lua
	print(LazyList.of(2, 4, 6):ForAll(function(n: number)
		return n % 2 == 0
	end)) --> true
	print(LazyList.from(1):ForAll(function(n: number)
		return n < 5
	end)) --> false
	```

	:::warning
	Never returns for an infinite list in which every element passes.
	:::

	@param predicate (value: T) -> boolean
	@return boolean
]=]
function LazyList.ForAll<T>(self: LazyList<T>, predicate: (value: T) -> boolean): boolean
	assert(type(predicate) == "function", "Bad predicate")

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return true
		end

		if not predicate(head) then
			return false
		end

		cell = cell._tail
	end
end

--[=[
	Returns true when an element equals `element`. This computes the elements up to the one found.
	`nil` is never an element, so the result for it is false, without computing anything.

	```lua
	print(LazyList.from(1):Contains(42)) --> true
	print(LazyList.of(1, 2):Contains(3)) --> false
	```

	:::warning
	Never returns for an infinite list that does not hold the element.
	:::

	@param element T
	@return boolean
]=]
function LazyList.Contains<T>(self: LazyList<T>, element: T): boolean
	if element == nil then
		return false
	end

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return false
		end

		if head == element then
			return true
		end

		cell = cell._tail
	end
end

--[=[
	Returns the position of the first element that equals `element`, or `nil` when there is none.
	The search starts at position `from`: one before the start searches the whole list, and
	`math.huge` finds nothing. This computes the elements up to the one found.

	```lua
	local letters = LazyList.of("a", "b", "a")

	print(letters:IndexOf("a")) --> 1
	print(letters:IndexOf("a", 2)) --> 3
	print(letters:IndexOf("c")) --> nil
	```

	:::warning
	Never returns for an infinite list that does not hold the element after `from`.
	:::

	@param element T
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function LazyList.IndexOf<T>(self: LazyList<T>, element: T, from: number?): number?
	assert(from == nil or isNumber(from), "Bad from")

	local start = if from then math.max(math.floor(from), 1) else 1
	if element == nil or start == math.huge then
		return nil
	end

	local cell: any = self
	local position = 1
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return nil
		end

		if position >= start and head == element then
			return position
		end

		cell = cell._tail
		position += 1
	end
end

--[=[
	Returns the position of the first element that passes the predicate, or `nil` when none does.
	The search starts at position `from`: one before the start searches the whole list, and
	`math.huge` finds nothing. This computes the elements up to the one found.

	```lua
	print(LazyList.from(1):IndexWhere(function(n: number)
		return n * n > 50
	end)) --> 8
	```

	:::warning
	Never returns for an infinite list in which no element after `from` passes.
	:::

	@param predicate (value: T) -> boolean
	@param from number? -- The position to start searching at. Defaults to 1
	@return number?
]=]
function LazyList.IndexWhere<T>(self: LazyList<T>, predicate: (value: T) -> boolean, from: number?): number?
	assert(type(predicate) == "function", "Bad predicate")
	assert(from == nil or isNumber(from), "Bad from")

	local start = if from then math.max(math.floor(from), 1) else 1
	if start == math.huge then
		return nil
	end

	local cell: any = self
	local position = 1
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return nil
		end

		if position >= start and predicate(head) then
			return position
		end

		cell = cell._tail
		position += 1
	end
end

--[=[
	Returns true when `other` holds equal elements in the same order. This computes both lists up to
	the first difference, so it returns for an infinite list that differs from `other`. A lazy list
	is read lazily. Any other iterable is read at once.

	```lua
	print(LazyList.of(1, 2, 3):SameElements({ 1, 2, 3 })) --> true
	print(LazyList.from(1):SameElements({ 1, 2, 4 })) --> false
	```

	@param other IterableOnce<T>
	@return boolean
]=]
function LazyList.SameElements<T>(self: LazyList<T>, other: any): boolean
	return sameElements(self, lazyOf(other))
end

--[=[
	Returns true when the elements of the list, starting at position `offset`, begin with the
	elements of `other`. Every list starts with an empty `other`, at any offset. An offset before
	the start is the start. This computes the list only as far as the comparison needs, so it
	returns for an infinite list, unless `other` is an infinite list that this one starts with.
	`other` is read as [LazyList.SameElements] reads it.

	```lua
	print(LazyList.from(1):StartsWith({ 1, 2, 3 })) --> true
	print(LazyList.from(1):StartsWith({ 5, 6 }, 5)) --> true
	print(LazyList.of(1, 2):StartsWith({ 1, 2, 3 })) --> false
	```

	@param other IterableOnce<T>
	@param offset number? -- The position to start comparing at. Defaults to 1
	@return boolean
]=]
function LazyList.StartsWith<T>(self: LazyList<T>, other: any, offset: number?): boolean
	assert(offset == nil or isNumber(offset), "Bad offset")

	local prefix = lazyOf(other)
	force(prefix)
	if prefix._head == nil then
		return true
	end

	local start = if offset then math.max(math.floor(offset), 1) else 1
	if start == math.huge then
		return false
	end

	local cell: any = self
	for _ = 2, start do
		force(cell)
		if cell._head == nil then
			return false
		end

		cell = cell._tail
	end

	while true do
		force(prefix)
		local expected = prefix._head
		if expected == nil then
			return true
		end

		force(cell)
		local head = cell._head
		if head == nil or head ~= expected then
			return false
		end

		cell = cell._tail
		prefix = prefix._tail
	end
end

--[=[
	Finds the first element the partial function is defined for, and returns a `Some` holding its
	result, or `None` when it is defined for no element. This computes the elements up to the one
	found, and asks the partial function once per element.

	```lua
	local half = PartialFunction.new(function(value: number)
		return value % 2 == 0
	end, function(value: number)
		return value / 2
	end)

	print(LazyList.from(7):CollectFirst(half)) --> Some(4)
	```

	:::warning
	Never returns for an infinite list in which the partial function is defined for no element.
	:::

	@param partialFunction PartialFunction<T, U>
	@return Option<U>
]=]
function LazyList.CollectFirst<T, U>(
	self: LazyList<T>,
	partialFunction: PartialFunction.PartialFunction<T, U>
): Option.Option<U>
	assert(PartialFunction.isPartialFunction(partialFunction), "Bad partialFunction")

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return Option.none()
		end

		local result: any = partialFunction:ApplyOrElse(head, returnFallback)
		if not rawequal(result, FALLBACK) then
			return Option.some(result)
		end

		cell = cell._tail
	end
end

--[=[
	Computes every element, and returns the list itself. Use it before the elements are needed in a
	place where computing them would get in the way.

	```lua
	local list = LazyList.of(1, 2, 3)

	print(list) --> LazyList(<not computed>)
	print(list:Force()) --> LazyList(1, 2, 3)
	```

	A list that repeats itself, as the one in the example of [LazyList.cons], is computed once round
	and returned, as in Scala.

	:::warning
	Never returns for any other infinite list.
	:::

	@return LazyList<T>
]=]
function LazyList.Force<T>(self: LazyList<T>): LazyList<T>
	-- Scala's cycle detection: `fast` moves two cells for every cell `slow` moves, and meets it
	-- when the list repeats itself.
	local slow: any = self
	local fast: any = self

	force(fast)
	if fast._head == nil then
		return self
	end

	fast = fast._tail
	while not rawequal(slow, fast) do
		force(fast)
		if fast._head == nil then
			return self
		end

		fast = fast._tail
		force(fast)
		if fast._head == nil then
			return self
		end

		fast = fast._tail
		if rawequal(fast, slow) then
			return self
		end

		slow = slow._tail
	end

	return self
end

--[=[
	Returns the number of elements. This computes the whole list. `#list` is the same.

	```lua
	print(LazyList.range(0, 10):Size()) --> 10
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return number
]=]
function LazyList.Size<T>(self: LazyList<T>): number
	local count = 0
	local cell: any = self
	while true do
		force(cell)
		if cell._head == nil then
			return count
		end

		count += 1
		cell = cell._tail
	end
end

--[=[
	The same as [LazyList.Size].

	@return number
]=]
function LazyList.Length<T>(self: LazyList<T>): number
	return LazyList.Size(self)
end

--[=[
	Returns the number of elements when the whole list is computed already, and `nil` when it is
	not, or when the list repeats itself. This never computes anything, but it walks the computed
	elements, so it takes time proportional to their number, where Scala's `knownSize` is constant.

	```lua
	local list = LazyList.of(1, 2, 3)

	print(list:KnownSize()) --> nil
	list:Force()
	print(list:KnownSize()) --> 3
	```

	:::info
	Scala's `knownSize` returns `-1` for "unknown", and for a lazy list only knows the size of an
	empty one. Here a list that is completely computed knows its size.
	:::

	@return number?
]=]
function LazyList.KnownSize<T>(self: LazyList<T>): number?
	local slow: any = self
	local fast: any = self
	local count = 0
	while true do
		if fast._thunk ~= nil then
			return nil
		elseif fast._head == nil then
			return count
		end

		fast = fast._tail
		count += 1

		if fast._thunk ~= nil then
			return nil
		elseif fast._head == nil then
			return count
		end

		fast = fast._tail
		count += 1

		slow = slow._tail
		if rawequal(slow, fast) then
			return nil
		end
	end
end

--[=[
	Returns the last element. This computes the whole list. Errors when the list is empty.

	```lua
	print(LazyList.of(1, 2, 3):Last()) --> 3
	LazyList.empty():Last() --> error: [LazyList.Last] - last of empty LazyList
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return T
]=]
function LazyList.Last<T>(self: LazyList<T>): T
	local cell: any = self
	force(cell)
	if cell._head == nil then
		error("[LazyList.Last] - last of empty LazyList")
	end

	while true do
		local tail = cell._tail
		force(tail)
		if tail._head == nil then
			return cell._head
		end

		cell = tail
	end
end

--[=[
	Returns a `Some` holding the last element, or `None` when the list is empty. This computes the
	whole list.

	```lua
	print(LazyList.of(1, 2, 3):LastOption()) --> Some(3)
	print(LazyList.empty():LastOption()) --> None
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return Option<T>
]=]
function LazyList.LastOption<T>(self: LazyList<T>): Option.Option<T>
	local cell: any = self
	force(cell)
	if cell._head == nil then
		return Option.none()
	end

	while true do
		local tail = cell._tail
		force(tail)
		if tail._head == nil then
			return Option.some(cell._head)
		end

		cell = tail
	end
end

--[=[
	Calls `f` with every element, in order. This computes the whole list, one element at a time.

	```lua
	LazyList.of("a", "b"):ForEach(print)
	--> a
	--> b
	```

	:::warning
	Never returns for an infinite list, unless `f` errors.
	:::

	@param f (value: T) -> ()
]=]
function LazyList.ForEach<T>(self: LazyList<T>, f: (value: T) -> ()): ()
	assert(type(f) == "function", "Bad f")

	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return
		end

		f(head)
		cell = cell._tail
	end
end

--[=[
	Combines the elements into one value, from the first to the last. `f` receives the value so
	far, which starts as `zero`, and the next element, and returns the new value so far. This
	computes the whole list.

	```lua
	print(LazyList.of("a", "b", "c"):FoldLeft("", function(text: string, letter: string)
		return text .. letter
	end)) --> abc
	```

	:::warning
	Never returns for an infinite list.
	:::

	@param zero U -- The value to start with, which is the result for an empty list
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function LazyList.FoldLeft<T, U>(self: LazyList<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	assert(type(f) == "function", "Bad f")

	local accumulator = zero
	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return accumulator
		end

		accumulator = f(accumulator, head)
		cell = cell._tail
	end
end

--[=[
	The same as [LazyList.FoldLeft].

	```lua
	print(LazyList.range(1, 5):Fold(0, function(total: number, n: number)
		return total + n
	end)) --> 10
	```

	@param zero U -- The value to start with, which is the result for an empty list
	@param f (accumulator: U, value: T) -> U
	@return U
]=]
function LazyList.Fold<T, U>(self: LazyList<T>, zero: U, f: (accumulator: U, value: T) -> U): U
	return LazyList.FoldLeft(self, zero, f)
end

--[=[
	Combines the elements into one value, from the first to the last, starting with the first
	element. This computes the whole list. Errors when the list is empty: use
	[LazyList.ReduceOption] or [LazyList.FoldLeft] when it may be.

	```lua
	print(LazyList.of(3, 9, 4):Reduce(math.max)) --> 9
	LazyList.empty():Reduce(math.max) --> error: [LazyList.Reduce] - empty collection
	```

	:::warning
	Never returns for an infinite list.
	:::

	@param f (accumulator: T, value: T) -> T
	@return T
]=]
function LazyList.Reduce<T>(self: LazyList<T>, f: (accumulator: T, value: T) -> T): T
	assert(type(f) == "function", "Bad f")

	local cell: any = self
	force(cell)
	local accumulator = cell._head
	if accumulator == nil then
		error("[LazyList.Reduce] - empty collection")
	end

	while true do
		cell = cell._tail
		force(cell)
		local head = cell._head
		if head == nil then
			return accumulator
		end

		accumulator = f(accumulator, head)
	end
end

--[=[
	Combines the elements like [LazyList.Reduce], and returns the result in a `Some`, or `None`
	when the list is empty.

	```lua
	print(LazyList.of(3, 9, 4):ReduceOption(math.max)) --> Some(9)
	print(LazyList.empty():ReduceOption(math.max)) --> None
	```

	@param f (accumulator: T, value: T) -> T
	@return Option<T>
]=]
function LazyList.ReduceOption<T>(self: LazyList<T>, f: (accumulator: T, value: T) -> T): Option.Option<T>
	assert(type(f) == "function", "Bad f")

	if LazyList.IsEmpty(self) then
		return Option.none()
	end

	return Option.some(LazyList.Reduce(self, f))
end

--[=[
	Returns the number of elements that pass the predicate. This computes the whole list.

	```lua
	print(LazyList.range(1, 11):Count(function(n: number)
		return n % 3 == 0
	end)) --> 3
	```

	:::warning
	Never returns for an infinite list.
	:::

	@param predicate (value: T) -> boolean
	@return number
]=]
function LazyList.Count<T>(self: LazyList<T>, predicate: (value: T) -> boolean): number
	assert(type(predicate) == "function", "Bad predicate")

	local count = 0
	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return count
		end

		if predicate(head) then
			count += 1
		end

		cell = cell._tail
	end
end

--[=[
	Returns the sum of a list of numbers, which is 0 for the empty list. This computes the whole
	list.

	```lua
	print(LazyList.from(1):Take(100):Sum()) --> 5050
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return number
]=]
function LazyList.Sum(self: LazyList<number>): number
	local total = 0
	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return total
		end

		total += head
		cell = cell._tail
	end
end

--[=[
	Returns the product of a list of numbers, which is 1 for the empty list. This computes the
	whole list.

	```lua
	print(LazyList.range(1, 6):Product()) --> 120
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return number
]=]
function LazyList.Product(self: LazyList<number>): number
	local total = 1
	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return total
		end

		total *= head
		cell = cell._tail
	end
end

--[=[
	Returns the smallest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the smallest, the first of them is returned. This computes the
	whole list. Errors when the list is empty.

	```lua
	print(LazyList.of(3, 1, 2):Min()) --> 1
	print(LazyList.of("pear", "fig", "apple"):Min(Ordering.by(function(word: string)
		return #word
	end))) --> fig
	```

	:::warning
	Never returns for an infinite list.
	:::

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function LazyList.Min<T>(self: LazyList<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local elements = elementsOf(self)
	if #elements == 0 then
		error("[LazyList.Min] - empty collection")
	end

	return ScalaArrayOps.min(elements, comparing(ordering))
end

--[=[
	Returns the largest element according to `ordering`, or to [Ordering.natural] when none is
	given. When several elements are the largest, the first of them is returned. This computes the
	whole list. Errors when the list is empty.

	```lua
	print(LazyList.of(3, 1, 2):Max()) --> 3
	```

	:::warning
	Never returns for an infinite list.
	:::

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return T
]=]
function LazyList.Max<T>(self: LazyList<T>, ordering: Ordering.Ordering<T>?): T
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local elements = elementsOf(self)
	if #elements == 0 then
		error("[LazyList.Max] - empty collection")
	end

	return ScalaArrayOps.max(elements, comparing(ordering))
end

--[=[
	Returns a `Some` holding the smallest element, like [LazyList.Min], or `None` when the list is
	empty.

	```lua
	print(LazyList.of(3, 1, 2):MinOption()) --> Some(1)
	print(LazyList.empty():MinOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function LazyList.MinOption<T>(self: LazyList<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local elements = elementsOf(self)
	if #elements == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.min(elements, comparing(ordering)))
end

--[=[
	Returns a `Some` holding the largest element, like [LazyList.Max], or `None` when the list is
	empty.

	```lua
	print(LazyList.of(3, 1, 2):MaxOption()) --> Some(3)
	print(LazyList.empty():MaxOption()) --> None
	```

	@param ordering Ordering<T>? -- Defaults to [Ordering.natural]
	@return Option<T>
]=]
function LazyList.MaxOption<T>(self: LazyList<T>, ordering: Ordering.Ordering<T>?): Option.Option<T>
	assert(ordering == nil or Ordering.isOrdering(ordering), "Bad ordering")

	local elements = elementsOf(self)
	if #elements == 0 then
		return Option.none()
	end

	return Option.some(ScalaArrayOps.max(elements, comparing(ordering)))
end

--[=[
	Joins the elements into a string. Without arguments nothing goes between them. One argument is
	the separator. With more arguments they are what goes before the first element, the separator,
	and what goes after the last element, as in Scala's `mkString(start, sep, end)`, and one that
	is left out is the empty string. This computes the whole list.

	```lua
	local list = LazyList.of(1, 2, 3)

	print(list:MkString()) --> 123
	print(list:MkString(", ")) --> 1, 2, 3
	print(list:MkString("[", ", ", "]")) --> [1, 2, 3]
	```

	:::warning
	Never returns for an infinite list. `tostring` shows the elements computed so far instead.
	:::

	@param startOrSeparator string? -- The separator, or what goes before the first element when more arguments follow
	@param separator string? -- What goes between the elements
	@param finish string? -- What goes after the last element
	@return string
]=]
function LazyList.MkString<T>(self: LazyList<T>, startOrSeparator: string?, separator: string?, finish: string?): string
	assert(startOrSeparator == nil or type(startOrSeparator) == "string", "Bad startOrSeparator")
	assert(separator == nil or type(separator) == "string", "Bad separator")
	assert(finish == nil or type(finish) == "string", "Bad finish")

	local elements = elementsOf(self)
	if separator == nil and finish == nil then
		return ScalaArrayOps.mkString(elements, startOrSeparator)
	end

	return ScalaArrayOps.mkString(elements, separator, startOrSeparator, finish)
end

--[=[
	Returns a list of the elements in the opposite order. This computes the whole list, and the
	result is computed as well.

	```lua
	print(LazyList.of(1, 2, 3):Reverse()) --> LazyList(3, 2, 1)
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return LazyList<T>
]=]
function LazyList.Reverse<T>(self: LazyList<T>): LazyList<T>
	local reversed: any = EMPTY
	local cell: any = self
	while true do
		force(cell)
		local head = cell._head
		if head == nil then
			return reversed
		end

		reversed = computed(head, reversed)
		cell = cell._tail
	end
end

--[=[
	Returns a new array of the elements. This computes the whole list. The array is a copy, so
	changing it does not change the list.

	```lua
	local array = LazyList.range(1, 4):ToArray()

	print(table.concat(array, ", ")) --> 1, 2, 3
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return { T }
]=]
function LazyList.ToArray<T>(self: LazyList<T>): { T }
	return elementsOf(self)
end

--[=[
	Returns a [HashSet] of the elements. This computes the whole list. This is [HashSet.from] given
	the list, which errors for an element that is NaN.

	```lua
	print(LazyList.of(1, 2, 1):ToSet()) --> HashSet(1, 2)
	```

	:::warning
	Never returns for an infinite list.
	:::

	@return HashSet<T>
]=]
function LazyList.ToSet<T>(self: LazyList<T>): HashSet.HashSet<T>
	return HashSet.from(self)
end

--[=[
	Returns a [HashMap] of the elements, which must be [Tuple]s of a key and a value. This computes
	the whole list. A key that occurs more than once gets the value that comes last.

	```lua
	local scores = LazyList.of(Tuple.new("ana", 3), Tuple.new("bo", 5), Tuple.new("ana", 4)):ToMap()

	print(HashMap.isHashMap(scores)) --> true
	print(scores) --> HashMap(ana -> 4, bo -> 5)
	```

	Errors when an element is not a tuple of two, and with the errors of [HashMap.from].

	:::warning
	Never returns for an infinite list.
	:::

	@return HashMap<K, V>
]=]
function LazyList.ToMap<K, V>(self: LazyList<Tuple.Tuple<K, V>>): HashMap.HashMap<K, V>
	local elements = elementsOf(self)
	for index = 1, #elements do
		local element: any = elements[index]
		if not Tuple.isTuple(element) or element.n ~= 2 then
			error(string.format("[LazyList.ToMap] - expected a Tuple of 2, got %s", ScalaRunTime.stringOf(element)))
		end
	end

	return HashMap.from(elements)
end

--[=[
	Converts the list into another collection by handing it to the collection's `from`:
	`lazyList:To(List)` is a list of the elements. This is Scala's `to`. A strict collection
	computes the whole list.

	```lua
	print(LazyList.of(1, 2, 2):To(HashSet)) --> HashSet(1, 2)
	```

	:::warning
	Never returns for an infinite list, unless the collection is lazy itself: `To(LazyList)`
	returns the list as it is.
	:::

	@param factory { from: (source: LazyList<T>) -> C } -- A collection class, such as [List]
	@return C
]=]
function LazyList.To<T, C>(self: LazyList<T>, factory: { from: (source: any) -> C }): C
	assert(type(factory) == "table" and type(factory.from) == "function", "Bad factory")

	return (factory.from(self))
end

function LazyList.__eq(self: any, other: any): boolean
	-- Luau calls __eq for an object compared with itself too. A list is equal to itself without
	-- computing anything, even when it is infinite or holds NaN.
	if rawequal(self, other) then
		return true
	end

	if getmetatable(other) ~= LazyList then
		return false
	end

	return sameElements(self, other)
end

function LazyList.__tostring(self: any): string
	if self._thunk ~= nil then
		return "LazyList(<not computed>)"
	elseif self._head == nil then
		return "LazyList()"
	end

	local parts = { ScalaRunTime.stringOf(self._head) }
	local count = 1
	local function add(text: string)
		count += 1
		parts[count] = text
	end

	-- Scala's walk over the computed cells: a scout moves two cells for every cell the cursor moves,
	-- until it reaches the end of what is computed, or meets the cursor inside a cycle.
	local cursor: any = self
	local scout: any = self._tail
	if not rawequal(cursor, scout) and (scout._thunk ~= nil or not isSamePlace(cursor, scout)) then
		cursor = scout
		if isComputedNonEmpty(scout) then
			scout = scout._tail
			while not rawequal(cursor, scout) and isComputedNonEmpty(scout) and not isSamePlace(cursor, scout) do
				add(ScalaRunTime.stringOf(cursor._head))
				cursor = cursor._tail
				scout = scout._tail
				if isComputedNonEmpty(scout) then
					scout = scout._tail
				end
			end
		end
	end

	if not isComputedNonEmpty(scout) then
		-- The scout got to the end of what is computed, so there is no cycle
		while not rawequal(cursor, scout) do
			add(ScalaRunTime.stringOf(cursor._head))
			cursor = cursor._tail
		end

		if cursor._thunk ~= nil then
			add("<not computed>")
		end
	else
		-- The scout met the cursor in a cycle. A runner from the start then meets the scout where the
		-- cycle begins, and the cursor goes on round the cycle until it gets there.
		local runner: any = self
		local steps = 0
		while not isSamePlace(runner, scout) do
			runner = runner._tail
			scout = scout._tail
			steps += 1
		end

		if isSamePlace(cursor, scout) and steps > 0 then
			add(ScalaRunTime.stringOf(cursor._head))
			cursor = cursor._tail
		end

		while not isSamePlace(cursor, scout) do
			add(ScalaRunTime.stringOf(cursor._head))
			cursor = cursor._tail
		end

		add("<cycle>")
	end

	return "LazyList(" .. table.concat(parts, ", ") .. ")"
end

function LazyList.__len(self: any): number
	return LazyList.Size(self)
end

function LazyList.__iter(self: any): () -> (number?, any)
	local cell = self
	local index = 0

	return function(): (number?, any)
		force(cell)
		local head = cell._head
		if head == nil then
			return nil, nil
		end

		index += 1
		cell = cell._tail

		return index, head
	end
end

return LazyList
