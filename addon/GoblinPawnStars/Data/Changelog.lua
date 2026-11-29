--[[ Goblin Pawn Stars -------------------------------------------------------
    Data/Changelog.lua
    What each build changed, written once. `line` is the sentence the login
    message appends after "Updated · vX → vY"; `bullets` is what the update card
    lists. They used to live in two tables (CHANGE_NOTES in Modules/Clock.lua and
    WHATS_NEW in UI/WelcomeFrame.lua) and drifted: the card stopped at 1.7.5 while
    the chat line ran on to 2.11.0. One table, one place to write a release note.

    A version with no entry is not an error, but a build's own version should
    always have one: the harness fails if the newest entry is not `ns.VERSION`.
    Keep `line` under one sentence and `bullets` to four, because the card has
    four rows.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...

ns.Data.Changelog = {
    ["2.13.0"] = {
        line = "the shop window is opaque again: nameplates no longer read through it",
        bullets = {
            "Every panel now paints an opaque base under its decorative texture.",
            "Player nameplates and their subtitles no longer read across the header.",
            "The Dashboard, the Deed and the back room stop showing the world through them.",
        },
    },
    ["2.12.0"] = {
        line = "the update card lists what actually changed, from the same table the login line reads",
        bullets = {
            "The update card lists this build's changes instead of a generic line.",
            "It shows the newest note you have not seen, from the version you last opened.",
            "The card opens only when a note is missing nothing, and hides when there is none.",
            "The login line and the card read one table, so they cannot drift apart again.",
        },
    },
    ["2.11.0"] = {
        line = "every table in the back room now reacts to a hand in its own voice",
        bullets = {
            "Sable counts the pot without a word and takes the stake without triumph.",
            "Old Gristle laughs it off, gravel and all; the pit remembers worse nights.",
            "Baron Vex pays with the air of a man lending a coat.",
            "Nib keeps the room's own lines: the cheap table has no opinion.",
        },
    },
    ["2.10.0"] = {
        line = "the bag watcher now builds its event frame once, so a bag change costs one scan",
        bullets = {
            "The bag watcher builds its event frame once instead of on every call.",
            "A static audit fails the build on chat sends, bag writes or automation.",
        },
    },
    ["2.9.0"] = {
        line = "a damaged or imported save is repaired on load instead of crashing the shop",
        bullets = {
            "A damaged or imported save is repaired on load instead of crashing the shop.",
            "Customers left over from an old build are pruned before they reach the counter.",
        },
    },
    ["2.8.0"] = {
        line = "the room says what it thinks of you, and the ledger marks the week",
        bullets = {
            "The back room says what it thinks of you before you sit down.",
            "The ledger marks the day a new week begins.",
            "Your last session's numbers come back in one line at login.",
        },
    },
}
