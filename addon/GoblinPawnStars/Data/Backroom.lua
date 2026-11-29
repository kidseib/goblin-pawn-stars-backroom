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
        },
        open = {
            "{name} shakes the cup. \"Roll under me and you walk out heavier.\"",
            "{name} slides the die across the felt without a word.",
            "\"Ceiling's one hundred,\" {name} says. \"Try not to find the one.\"",
        },
        win = {
            "{name} pays up without blinking. \"Again?\"",
            "The pot slides your way. {name} does not look pleased.",
            "\"Beginner's luck,\" {name} mutters, counting out {pot}.",
        },
        lose = {
            "{name} sweeps the stake in. \"House always eats.\"",
            "The die comes up one. {name} smiles for the first time tonight.",
            "\"Bad number,\" {name} says, and means it.",
        },
        cap = {
            "{name} looks at the pot, then at the ceiling. \"I will not cover that. Take it and go.\"",
            "The felt is carrying more than the room is worth. {name} spreads both hands: no more riding.",
        },
        walk = {
            "You leave the stake on the felt and stand up. {name} lets you.",
            "\"Sensible,\" {name} says. \"Boring, but sensible.\"",
        },
        locked = {
            "The door behind the curtain is locked until the ledger is settled.",
        },
    },
}
