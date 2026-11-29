-- WoW Forever has no realms : characters belong to a "ruleset" (Normal, PvP, Roleplay, Roleplay PvP, Hardcore).
-- On Forever, DataStore uses the ruleset wherever other clients use the realm, so that every realm based feature
-- (keys, listings, guilds, alts...) works per ruleset.

local PLAYER = "Elara Dawnwhisper"			-- Forever names have a first name and a surname

-- Each ruleset, and the game rules that are active on it
local RULESETS = {
	{ name = "Normal",			rules = { PvPRuleset = false,	RPRuleset = false,	HardcoreRuleset = false } },
	{ name = "PvP",				rules = { PvPRuleset = true,	RPRuleset = false,	HardcoreRuleset = false } },
	{ name = "Roleplay",			rules = { PvPRuleset = false,	RPRuleset = true,		HardcoreRuleset = false } },
	{ name = "Roleplay PvP",	rules = { PvPRuleset = true,	RPRuleset = true,		HardcoreRuleset = false } },
	{ name = "Hardcore",			rules = { PvPRuleset = false,	RPRuleset = false,	HardcoreRuleset = true } },
}

-- Hardcore is not live yet (announced for after launch), so whether it can be combined with the other rules is unknown.
-- Hardcore characters can only interact with each other, so they must never be grouped with characters of another ruleset.
local HARDCORE_COMBINATIONS = {
	{ PvPRuleset = true,		RPRuleset = false,	HardcoreRuleset = true },
	{ PvPRuleset = false,	RPRuleset = true,		HardcoreRuleset = true },
	{ PvPRuleset = true,		RPRuleset = true,		HardcoreRuleset = true },
}

-- The Forever profile uses the Roleplay ruleset
local RULESET = "Roleplay"

local function Boot(options)
	return Sandbox.Boot("Forever", options)
end

-- Boots like the game, with a module : modules load, and register their tables, between ADDON_LOADED and PLAYER_LOGIN
local function BootWithModule(options)
	local ds = Sandbox.Load("Forever", options):FireAddonLoaded()

	ds.DataStore:RegisterModule({
		addon = {},
		addonName = "DataStore_Containers",
		characterIdTables = { ["DataStore_Containers_Characters"] = {} },
	})

	return ds:FireLogin()
end

-- Boots on a given ruleset
local function BootOnRuleset(rules, options)
	options = options or {}
	options.client = options.client or {}
	options.client.gameRules = rules
	return Sandbox.Boot("Forever", options)
end

describe("Forever", function()

	describe("current character", function()
		for _, ruleset in ipairs(RULESETS) do
			it("on the " .. ruleset.name .. " ruleset, uses the ruleset as its realm", function()
				local DS = BootOnRuleset(ruleset.rules).DataStore
				expect.equal(DS.ThisRealm, ruleset.name)
				expect.equal(DS.ThisCharKey, "Default." .. ruleset.name .. "." .. PLAYER)
			end)
		end

		for _, rules in ipairs(HARDCORE_COMBINATIONS) do
			local label = (rules.PvPRuleset and "PvP " or "") .. (rules.RPRuleset and "Roleplay " or "")
			it("on Hardcore combined with " .. label .. "rules, uses Hardcore as its realm", function()
				local DS = BootOnRuleset(rules).DataStore
				expect.equal(DS.ThisRealm, "Hardcore")
			end)
		end

		it("keeps the surname in the key, and splits the key back correctly", function()
			local DS = Boot().DataStore
			local account, realm, name = DS:GetCharacterInfoByID(DS.ThisCharID)

			expect.equal(account, "Default")
			expect.equal(realm, RULESET)
			expect.equal(name, PLAYER)
		end)

		it("is found by its full name", function()
			local DS = Boot().DataStore
			expect.equal(DS:GetCharacter(PLAYER), DS.ThisCharKey)
			expect.equal(DS:GetCharacter(PLAYER, RULESET, "Default"), DS.ThisCharKey)
			expect.isTrue(DS:IsCurrentPlayer(PLAYER, RULESET, "Default"))
		end)

		it("keeps the same key and ID in the next session", function()
			local first = Boot()
			local DS = Boot({ savedVariables = first:SavedVariables() }).DataStore

			expect.equal(DS.ThisCharKey, first.DataStore.ThisCharKey)
			expect.equal(DS.ThisCharID, first.DataStore.ThisCharID)
			expect.equal(DS:GetNumCharactersInDB(), 1)
		end)
	end)

	describe("characters on several rulesets", function()
		local function BootWithAlts()
			return Boot({
				savedVariables = fixtures.SavedVariables({
					characters = {
						"Default.Roleplay.Zeph Brightwater",		-- 1
						"Default.PvP.Kael Stormborn",				-- 2
						"Default.Normal.Ayla Thornfield",			-- 3
					},
				}),
			})
		end

		it("lists the characters of the current ruleset by default", function()
			local DS = BootWithAlts().DataStore
			expect.keys(DS:GetCharacters(), { "Zeph Brightwater", PLAYER })
		end)

		it("lists the characters of another ruleset", function()
			local DS = BootWithAlts().DataStore
			expect.keys(DS:GetCharacters("PvP"), { "Kael Stormborn" })
		end)

		it("lists the rulesets as realms", function()
			local DS = BootWithAlts().DataStore
			expect.keys(DS:GetRealms(), { "Roleplay", "PvP", "Normal" })
		end)

		it("IterateCharactersSorted starts with the current ruleset", function()
			local DS = BootWithAlts().DataStore
			local rulesets = {}

			DS:IterateCharactersSorted(nil, nil, function(account, realm, name, key)
				if rulesets[#rulesets] ~= realm then table.insert(rulesets, realm) end
			end)

			expect.same(rulesets, { "Roleplay", "Normal", "PvP" })
		end)
	end)

	describe("data saved before rulesets were supported", function()
		-- Since the Nov 20, 2026 hotfix, GetRealmName() returns "" on Forever : characters were saved with an empty realm, "Default..Name"
		local OLD_KEY = "Default.." .. PLAYER
		local NEW_KEY = "Default." .. RULESET .. "." .. PLAYER

		local function OldSavedVariables()
			local sv = fixtures.SavedVariables({
				characters = {
					OLD_KEY,												-- 1 : the character logging in
					"Default..Bram Ironfoot",						-- 2 : another character, ruleset unknown until it logs in
				},
				guids = { "Player-7055-00000005", "Player-7055-00000006" },
			})
			-- Data of another module, by character ID
			sv.DataStore_Containers_Characters = { [1] = { owner = PLAYER }, [2] = { owner = "Bram Ironfoot" } }
			return sv
		end

		it("moves the current character to its ruleset, with the same ID", function()
			local DS = Boot({ savedVariables = OldSavedVariables() }).DataStore

			expect.equal(DS.ThisCharKey, NEW_KEY)
			expect.equal(DS.ThisCharID, 1)
			expect.equal(DS:GetCharacterID(NEW_KEY), 1)
			expect.equal(DS:GetCharacterKey(1), NEW_KEY)
		end)

		it("forgets the old key, without creating a new character", function()
			local DS = Boot({ savedVariables = OldSavedVariables() }).DataStore

			expect.isNil(DS:GetCharacterID(OLD_KEY))
			expect.equal(DS:GetNumCharactersInDB(), 2)
		end)

		it("keeps the character's data in the other modules", function()
			local ds = Boot({ savedVariables = OldSavedVariables() })
			expect.same(ds.env.DataStore_Containers_Characters[ds.DataStore.ThisCharID], { owner = PLAYER })
		end)

		it("leaves other characters as they are, until they log in", function()
			local DS = Boot({ savedVariables = OldSavedVariables() }).DataStore

			expect.equal(DS:GetCharacterID("Default..Bram Ironfoot"), 2)
			expect.equal(DS:GetCharacter("Bram Ironfoot", ""), "Default..Bram Ironfoot")
		end)

		it("moves the other character to its own ruleset when it logs in", function()
			local first = Boot({ savedVariables = OldSavedVariables() })
			local DS = BootOnRuleset(RULESETS[2].rules, {		-- PvP
				client = { playerName = "Bram", playerSurname = "Ironfoot", guid = "Player-7055-00000006" },
				savedVariables = first:SavedVariables(),
			}).DataStore

			expect.equal(DS.ThisCharKey, "Default.PvP.Bram Ironfoot")
			expect.equal(DS.ThisCharID, 2)
			expect.equal(DS:GetNumCharactersInDB(), 2)
			expect.keys(DS:GetRealms(), { "Roleplay", "PvP" })
		end)

		it("does nothing more in the next session", function()
			local first = Boot({ savedVariables = OldSavedVariables() })
			local second = Boot({ savedVariables = first:SavedVariables() })

			expect.same(second:SavedVariables().DataStore_CharacterIDs, first:SavedVariables().DataStore_CharacterIDs)
		end)

		it("moves the character's guild to its ruleset, with the same ID", function()
			local GUILD = "Order of Dawn"
			local sv = OldSavedVariables()
			sv.DataStore_GuildIDs = fixtures.SetAndList({ "Default.." .. GUILD })
			sv.DataStore_CharacterGuilds = { [1] = 1 }
			sv.DataStore_GuildFactions = { [1] = "Alliance" }

			local ds = Boot({ client = { guild = { name = GUILD } }, savedVariables = sv }):FireEvent("PLAYER_GUILD_UPDATE")
			local DS = ds.DataStore
			local guildKey = "Default." .. RULESET .. "." .. GUILD

			expect.equal(DS:GetGuild(), guildKey)
			expect.equal(ds:SavedVariables().DataStore_GuildIDs.Set[guildKey], 1)
			expect.isNil(ds:SavedVariables().DataStore_GuildIDs.Set["Default.." .. GUILD])
			expect.equal(DS:GetGuildName(DS.ThisCharKey), GUILD)
		end)

	end)

	describe("data saved before the realm was hidden", function()
		-- Until the Nov 20, 2026 hotfix, GetRealmName() returned a hidden server name on Forever (ex: "CAMWOW US2 Realm 11 RP").
		local PRE_HOTFIX_REALM = "CAMWOW US2 Realm 11 RP"
		local PRE_HOTFIX_KEY = "Default." .. PRE_HOTFIX_REALM .. "." .. PLAYER
		local NEW_KEY = "Default." .. RULESET .. "." .. PLAYER

		local function PreHotfixSavedVariables()
			local sv = fixtures.SavedVariables({
				characters = {
					PRE_HOTFIX_KEY,											-- 1 : the character logging in
					"Default." .. PRE_HOTFIX_REALM .. ".Bram Ironfoot",	-- 2 : another character, ruleset unknown until it logs in
				},
				guids = { "Player-7055-00000005", "Player-7055-00000006" },
			})
			sv.DataStore_Containers_Characters = { [1] = { owner = PLAYER }, [2] = { owner = "Bram Ironfoot" } }
			return sv
		end

		it("moves the current character to its ruleset, with the same ID", function()
			local DS = BootWithModule({ savedVariables = PreHotfixSavedVariables() }).DataStore

			expect.equal(DS.ThisCharKey, NEW_KEY)
			expect.equal(DS.ThisCharID, 1)
			expect.equal(DS:GetCharacterKey(1), NEW_KEY)
			expect.isNil(DS:GetCharacterID(PRE_HOTFIX_KEY))
		end)

		it("keeps the character's data in the other modules", function()
			local ds = BootWithModule({ savedVariables = PreHotfixSavedVariables() })
			expect.same(ds.env.DataStore_Containers_Characters[1], { owner = PLAYER })
		end)

		it("leaves the other characters of that realm as they are, until they log in", function()
			local ds = BootWithModule({ savedVariables = PreHotfixSavedVariables() })

			expect.equal(ds.DataStore:GetCharacterID("Default." .. PRE_HOTFIX_REALM .. ".Bram Ironfoot"), 2)
			expect.same(ds.env.DataStore_Containers_Characters[2], { owner = "Bram Ironfoot" })
		end)

		it("moves the character's guild to its ruleset, with the same ID", function()
			local GUILD = "Order of Dawn"
			local sv = PreHotfixSavedVariables()
			sv.DataStore_GuildIDs = fixtures.SetAndList({ "Default." .. PRE_HOTFIX_REALM .. "." .. GUILD })
			sv.DataStore_CharacterGuilds = { [1] = 1 }
			sv.DataStore_GuildFactions = { [1] = "Alliance" }

			local ds = Boot({ client = { guild = { name = GUILD } }, savedVariables = sv }):FireEvent("PLAYER_GUILD_UPDATE")
			local guildKey = "Default." .. RULESET .. "." .. GUILD

			expect.equal(ds.DataStore:GetGuild(), guildKey)
			expect.equal(ds:SavedVariables().DataStore_GuildIDs.Set[guildKey], 1)
		end)

		it("never moves a character of another account", function()
			local OTHER_ACCOUNT_KEY = "Imported." .. PRE_HOTFIX_REALM .. "." .. PLAYER
			local DS = Boot({ savedVariables = fixtures.SavedVariables({ characters = { OTHER_ACCOUNT_KEY } }) }).DataStore

			expect.equal(DS:GetCharacterID(OTHER_ACCOUNT_KEY), 1)
			expect.equal(DS.ThisCharID, 2)
		end)
	end)

	describe("duplicates of the current character", function()
		-- A character used before and after the hotfix was saved twice : under its pre-hotfix realm, then under an empty realm.
		-- The most recent entry is kept : only it has the current state of what is saved when visiting something (bank, mail...).
		local PRE_HOTFIX_KEY = "Default.CAMWOW US2 Realm 11 RP." .. PLAYER
		local OLD_KEY = "Default.." .. PLAYER
		local NEW_KEY = "Default." .. RULESET .. "." .. PLAYER
		local GUID = "Player-7055-00000005"

		local function DuplicatesSavedVariables(keys)
			local sv = fixtures.SavedVariables({
				characters = { keys[1], "Default..Bram Ironfoot", keys[2] },		-- 1 and 3 : the character logging in
				guids = { GUID, "Player-7055-00000006", GUID },
			})
			sv.DataStore_Containers_Characters = { [1] = { saved = "first" }, [2] = { owner = "Bram Ironfoot" }, [3] = { saved = "last" } }
			return sv
		end

		local function BootWithDuplicates(keys)
			return BootWithModule({ savedVariables = DuplicatesSavedVariables(keys or { PRE_HOTFIX_KEY, OLD_KEY }) })
		end

		it("keeps the most recent entry, moved to the ruleset", function()
			local DS = BootWithDuplicates().DataStore

			expect.equal(DS.ThisCharID, 3)
			expect.equal(DS:GetCharacterKey(3), NEW_KEY)
			expect.isNil(DS:GetCharacterID(OLD_KEY))
		end)

		it("deletes the older entry", function()
			local DS = BootWithDuplicates().DataStore

			expect.isNil(DS:GetCharacterID(PRE_HOTFIX_KEY))
			expect.keys(DS:GetRealms(), { RULESET, "" })		-- "" : Bram, until he logs in
		end)

		it("deletes the data of the older entry in all modules", function()
			local ds = BootWithDuplicates()
			local data = ds.env.DataStore_Containers_Characters

			expect.isNil(data[1])
			expect.same(data[3], { saved = "last" })
		end)

		it("finds the character by its GUID", function()
			local DS = BootWithDuplicates().DataStore
			expect.equal(DS:GetCharacterIDByGUID(GUID), 3)
		end)

		it("never deletes another character", function()
			local ds = BootWithDuplicates()

			expect.equal(ds.DataStore:GetCharacterID("Default..Bram Ironfoot"), 2)
			expect.same(ds.env.DataStore_Containers_Characters[2], { owner = "Bram Ironfoot" })
		end)

		it("keeps the ruleset entry if there is one, and deletes the others", function()
			-- ex: after using an older version of DataStore again, then updating
			local ds = BootWithDuplicates({ NEW_KEY, OLD_KEY })
			local DS = ds.DataStore

			expect.equal(DS.ThisCharID, 1)
			expect.equal(DS:GetCharacterIDByGUID(GUID), 1)
			expect.isNil(DS:GetCharacterID(OLD_KEY))
			expect.isNil(ds.env.DataStore_Containers_Characters[3])
			expect.same(ds.env.DataStore_Containers_Characters[1], { saved = "first" })
		end)

		it("does nothing more in the next session", function()
			local first = BootWithDuplicates()
			local second = Boot({ savedVariables = first:SavedVariables() })

			expect.same(second:SavedVariables().DataStore_CharacterIDs, first:SavedVariables().DataStore_CharacterIDs)
		end)
	end)

	describe("guilds", function()
		local GUILD = "Order of Dawn"

		it("uses the ruleset in the guild key", function()
			local DS = Boot({ client = { guild = { name = GUILD } } }):FireEvent("PLAYER_GUILD_UPDATE").DataStore
			expect.equal(DS:GetThisGuildKey(), "Default." .. RULESET .. "." .. GUILD)
			expect.equal(DS:GetGuild(), "Default." .. RULESET .. "." .. GUILD)
		end)

		it("only announces guild alts of the same ruleset", function()
			local guildKey = "Default." .. RULESET .. "." .. GUILD
			local ds = Boot({
				client = { guild = { name = GUILD } },
				savedVariables = fixtures.SavedVariables({
					characters = {
						"Default.Roleplay.Zeph Brightwater",		-- 1 : same ruleset, same guild	=> announced
						"Default.PvP.Kael Stormborn",				-- 2 : other ruleset, same guild	=> not announced
					},
					guilds = { guildKey },
					characterGuilds = { [1] = 1, [2] = 1 },
				}),
			}):FireEvent("PLAYER_GUILD_UPDATE")

			local alts
			for _, message in ipairs(ds.sentMessages) do
				if message.distribution == "GUILD" then alts = message.values[2] end
			end
			expect.equal(alts, "Zeph Brightwater")
		end)
	end)

	describe("without the ruleset API", function()
		-- Should the game rules API ever disappear, DataStore must keep working as it did before rulesets.
		it("falls back to the realm name", function()
			local DS = BootOnRuleset(false).DataStore		-- false : no game rules API (nil would keep the profile's)
			expect.equal(DS.ThisRealm, "")
			expect.equal(DS.ThisCharKey, "Default.." .. PLAYER)
		end)
	end)
end)

describe("Rulesets on realm based clients", function()
	-- Other clients may also have a game rules API. Rulesets are a Forever concept : the realm must always be used.
	for _, clientName in ipairs(clients.RealmBased) do
		it(clientName .. " uses the realm, even if the ruleset game rules exist and are active", function()
			local client = clients.Get(clientName)
			local DS = Sandbox.Boot(clientName, {
				client = { gameRules = { PvPRuleset = true, RPRuleset = true, HardcoreRuleset = true } },
			}).DataStore

			expect.equal(DS.ThisRealm, client.realm)
			expect.equal(DS.ThisCharKey, "Default." .. client.realm .. "." .. client.playerName)
		end)
	end
end)
