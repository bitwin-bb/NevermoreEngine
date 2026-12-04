--!strict
--[=[
	Support that the classes of this package share, as `scala.runtime.ScalaRunTime` is for Scala's
	own library. It holds the one rule for how a value is shown inside another value, which is what
	makes `tostring` of an [Option], a [List] or a case class read the way Scala prints them.

	https://www.scala-lang.org/api/current/scala/runtime/ScalaRunTime$.html

	```lua
	print(ScalaRunTime.stringOf(Tuple.new("a", 1))) --> (a, 1)
	print(Option.some(Tuple.new("a", 1))) --> Some((a, 1))
	```

	:::info
	Scala prints a tuple as `(a,1)`. Here the fields are separated by a comma and a space, as the
	elements of every collection in this package are.
	:::

	@class ScalaRunTime
]=]

local require = require(script.Parent.loader).load(script)

local Tuple = require("Tuple")

local ScalaRunTime = {}

--[=[
	Returns the text a value is shown as inside another value. This is `tostring`, except that a
	[Tuple] is put in parentheses with each of its fields shown the same way, so a tuple inside a
	tuple keeps its own parentheses. A string is not quoted.

	```lua
	print(ScalaRunTime.stringOf(5)) --> 5
	print(ScalaRunTime.stringOf("text")) --> text
	print(ScalaRunTime.stringOf(Tuple.new(1, "a"))) --> (1, a)
	print(ScalaRunTime.stringOf(Tuple.new(1, Tuple.new(2, 3)))) --> (1, (2, 3))
	print(ScalaRunTime.stringOf(Tuple.new())) --> ()
	```

	:::info
	`tostring` of a [Tuple] on its own has no parentheses: `tostring(Tuple.new(1, "a"))` is `1, a`.
	:::

	@param value any
	@return string
]=]
function ScalaRunTime.stringOf(value: any): string
	if not Tuple.isTuple(value) then
		return tostring(value)
	end

	local count = value.n
	local parts = table.create(count)
	for index = 1, count do
		parts[index] = ScalaRunTime.stringOf(value[index])
	end

	return "(" .. table.concat(parts, ", ") .. ")"
end

return ScalaRunTime
