-- Books and bookshelves; apples, bowls and mushroom stew. (Eating them is in mcl_player with the other food.)
local furnaces = require("furnaces")

mcl.item("apple", "Apple")
mcl.item("bowl", "Bowl")
mcl.item("mushroom_stew", "Mushroom Stew")
mcl.stack_size.mushroom_stew = 1
mcl.item("book", "Book")

mcl.shaped("bowl", 4, { "p p", " p " }, { p = "planks" })
mcl.shapeless("mushroom_stew", 1, { "mushroom_brown", "mushroom_red", "bowl" })
mcl.shapeless("book", 1, { "paper", "paper", "paper", "leather" })

engine.register_block("bookshelf", 1, 1, 1,
    { top = "mcl_planks.png", bottom = "mcl_planks.png", sides = "mcl_bookshelf.png" }, nil,
    { description = "Bookshelf", hardness = 1.5, tool = "axe", groups = { wood = 1 } })
mcl.shaped("bookshelf", 1, { "ppp", "bbb", "ppp" }, { p = "planks", b = "book" })
furnaces.register_fuel("bookshelf", 15)

-- a broken bookshelf gives back its books
local loot = loot or require("loot")
loot.set("block:bookshelf", { { "book", 3, 3 } })
