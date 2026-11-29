--[[ Goblin Pawn Stars -------------------------------------------------------
    Data/Backroom.lua
    Tuning and voice for the back room: the Baron's deathroll table.

    A deathroll is the oldest back-room game there is. Both sides roll a die
    that starts at `opening`, and whoever rolls a 1 loses the hand. Any other
    number becomes the new ceiling for the other side, so the numbers only ever
    shrink and every roll is a short one. Nobody can quit mid-hand: the stake is
    escrowed when the hand opens, which is also what stops a reload from walking
    out of a bad opening roll.

    Every credit that changes hands here was on the table first and the house
    takes `rake` of the doubled pot, so the table is a small tax on a fair coin.
    Sitting down can never print credits.

    rungs[i].tier : the shop tier that table will deal with. A stall gets the
                   dockhands; the Baron only sits with a real shop.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...

ns.Data = ns.Data or {}

ns.Data.Backroom = {
    -- The classic opening: roll 1-100, lowest number wins the argument.
    opening = 100,
    -- House cut of the doubled pot. This is the whole edge on an honest coin.
    rake = 0.08,
    -- A hand is a hand: winning one is worth a little standing, losing one is
    -- not worth a second punishment (the stake already paid for it).
    repWin = 1,

    -- Each table opens on a different number. A lower opening is a shorter
    -- argument, not a better one: the coin stays honest and the rake unchanged,
    -- so the only thing that moves is how long a hand lasts and how fast the
    -- ceiling runs out. The bigger the table, the less patience it has.
    --
    -- `rep` is standing won with a hand. Only the two big tables are worth
    -- telling people about, and standing is never money.
    rungs = {
        {
            stake = 50,
            tier = 1,
            opening = 100,
            rep = 1,
            name = "Nib Copperthumb",
            title = "dock runner with somebody else's dice",
            purse = "50 gc and a grudge",
        },
        {
            stake = 200,
            tier = 2,
            opening = 100,
            rep = 1,
            name = "Sable the Fence",
            title = "buys things that were never lost",
            purse = "200 gc and a very good memory",
        },
        {
            stake = 800,
            tier = 3,
            opening = 60,
            rep = 2,
            name = "Old Gristle",
            title = "ran the pit before the pit had a name",
            purse = "800 gc in a sock",
        },
        {
            stake = 3000,
            tier = 4,
            opening = 40,
            rep = 3,
            name = "Baron Vex",
            title = "owns the room, the dice and the lamp",
            purse = "3,000 gc and no sense of humour",
        },
    },

    -- Spoken at the table. {name} is the opponent, {pot} the doubled stake,
    -- {rake} the house cut and {roll} whatever number the line needs.
    lines = {
        greeting = {
            "Sit. The dice are honest and the room is not.",
            "You brought coin. Good. Everybody brings coin.",
            "One die, one number, no arguments. That is the whole game.",
            "The lamp is low on purpose. Nobody here wants to be seen losing.",
            "You are the shop that pays its debts, then. Sit down.",
            "Rule one: the die does not care who you are.",
            "There is no clock down here. There is only the next hand.",
        },
        open = {
            "{name} shakes the cup. \"Roll under me and you walk out heavier.\"",
            "{name} slides the die across the felt without a word.",
            "\"{stake} on the felt,\" {name} says. \"Now we find out what kind of shop you run.\"",
            "{name} counts your coin twice, then nods.",
            "\"Same table, same die,\" {name} says. \"Different luck, maybe.\"",
            "{name} taps the felt where your stake sits. \"That stays there until somebody finds a one.\"",
            "\"You throw first,\" {name} says. \"Guests always throw first.\"",
        },
        win = {
            "{name} pays up without blinking. \"Again?\"",
            "The pot slides your way. {name} does not look pleased.",
            "\"Beginner's luck,\" {name} mutters, counting out {pot}.",
            "{pot} gc crosses the felt. {name} watches every coin of it go.",
            "\"The die likes you,\" {name} says. \"It will get over that.\"",
            "{name} pushes the pot over with two fingers, like it might bite.",
            "\"One,\" {name} says, and the hand is yours: {pot} gc.",
            "{name} sighs. Somewhere a ledger gets a new line in it.",
        },
        lose = {
            "{name} sweeps the stake in. \"House always eats.\"",
            "The die comes up one. {name} smiles for the first time tonight.",
            "\"Bad number,\" {name} says, and means it.",
            "One. The whole hand was one throw from the end.",
            "{name} takes the stake without hurrying. \"Want to go again?\"",
            "\"That is the game,\" {name} says. \"Not a trick. Just the game.\"",
            "Your coin joins the pile on {name}'s side of the felt.",
            "{name} does not gloat. That is somehow worse.",
        },
        cap = {
            "{name} looks at the pot, then at the ceiling. \"I will not cover that. Take it and go.\"",
            "The felt is carrying more than the room is worth. {name} spreads both hands: no more riding.",
        },
        walk = {
            "You leave the stake on the felt and stand up. {name} lets you.",
            "\"Sensible,\" {name} says. \"Boring, but sensible.\"",
            "You push your chair back. {name} does not look up from the dice.",
            "\"Mind the step,\" {name} says, as if you were a customer.",
        },
        run = {
            "Three in a row. {name} has stopped pretending not to care.",
            "\"That is three,\" {name} says. \"Do you want to keep pushing it?\"",
            "The felt is starting to look like your side of the table.",
            "Somebody at the door has stopped talking to watch.",
        },
        bigpot = {
            "The pot is {pot} gc. {name} looks at it a while before paying.",
            "\"{pot},\" {name} says slowly, as if the number might change.",
            "That is a pot worth telling somebody about. {name} knows it.",
        },
        sitout = {
            "You take your coin back before the first throw. {name} does not object.",
            "\"Smarter than most,\" {name} says, and means it.",
        },
        -- What the table says to a shop it already knows. One pool per standing
        -- rank (see STANDING in Modules/Backroom.lua), and none of them name a
        -- table: the greeting is spoken wherever the player sits down.
        regard2 = {
            "The room has seen you before. Somebody has already pulled out a chair.",
            "\"Back again,\" the dealer says. It is not a question.",
            "You are not a stranger here any more, and nobody says so out loud.",
        },
        regard3 = {
            "One of the runners nods at you before you reach the felt. That is new.",
            "\"Your usual table,\" the dealer says, and means the one with the worst lamp.",
            "Somebody has already put your coin down for you. Nobody mentions it.",
        },
        regard4 = {
            "The room goes a little quieter when you sit down. Not much. Enough.",
            "\"They know your name upstairs,\" the dealer says. \"That is not always good.\"",
            "A chair is pulled out before you ask. Nobody is surprised you came.",
        },
        regard5 = {
            "Every table in the room knows what you are. The dice still do not care.",
            "\"Sit wherever,\" the dealer says. \"It is all your felt eventually.\"",
            "The room watches you stack the coin, and nobody offers to help.",
        },
        locked = {
            "The door behind the curtain is locked until the ledger is settled.",
        },
        -- What each named table says when a hand resolves. The room's own `win` and
        -- `lose` pools are the voice of the felt itself; these belong to the opponent
        -- across it. Keyed `win<N>`/`lose<N>` by rung (see `Backroom.ReactionKey`), and
        -- deliberately absent for Nib: rung one sits with anyone and has no opinion,
        -- which is the same joke the regard line tells. Only {pot} and {stake} are
        -- needed, so a table can never invent a number the hand did not have.
        win2 = {
            "Sable counts out {pot} gc without a word, then squares the deck.",
            "\"Correct,\" Sable says, as if the hand had been a form filled in wrong.",
            "{pot} gc slides across the felt. Sable has already stopped looking at it.",
        },
        lose2 = {
            "Sable takes {stake} gc and writes something short in a book you cannot read.",
            "\"One,\" Sable notes. There is no triumph in it at all.",
            "The stake is gone. Sable deals again before the coin stops moving.",
        },
        win3 = {
            "Old Gristle laughs, all gravel. \"{pot} gc. The pit remembers worse nights.\"",
            "\"{pot},\" Gristle says. \"Spend it before the room does.\"",
            "Gristle pays you {pot} and taps the felt twice, like closing a ledger.",
        },
        lose3 = {
            "\"That is {stake} the pit keeps,\" Gristle says, almost kindly.",
            "Gristle takes the coin and rolls his shoulders. He has done this a thousand times.",
            "\"Die is honest,\" Gristle says. \"Your luck is not.\"",
        },
        win4 = {
            "Baron Vex pays {pot} gc with the air of a man lending a coat.",
            "\"Enjoy it,\" Vex says. \"The lamp was in your eyes, not mine.\"",
            "{pot} gc. Vex is already explaining the hand to somebody else.",
        },
        lose4 = {
            "Vex collects {stake} and does not bother to hide the smile.",
            "\"The room always eats,\" Vex says. \"It is the only guest that never leaves.\"",
            "{stake} gc leaves your side of the felt. Vex straightens the pile before taking it.",
        },
    },
}
