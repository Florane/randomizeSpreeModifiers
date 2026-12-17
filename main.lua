dofile(ModPath .. "automenubuilder.lua")
dofile(ModPath .. "randomlib.lua")
dofile(ModPath .. "queuelib.lua")

local debug = false
do
	local file = io.open(ModPath .. "debug.txt")
	if file then
		debug = true
		file:close()
	end
end

if not RandomizeSpreeModifiers then
	_G.RandomizeSpreeModifiers = _G.RandomizeSpreeModifiers or {}
	RandomizeSpreeModifiers._save_path = SavePath .. "RandomizeSpreeModifiers.txt"
	RandomizeSpreeModifiers.settings = {
		loud = true,
		stealth = true,
		forced = false,
		loud_size = 1,
		stealth_size = 2,
		forced_size = 1
	}
	local size_selector = {"menu_RSM_0","menu_RSM_1","menu_RSM_2","menu_RSM_3","menu_RSM_4","menu_RSM_5","menu_RSM_6","menu_RSM_7"}
	RandomizeSpreeModifiers.values = {
		loud_size = size_selector,
		stealth_size = size_selector,
		forced_size = size_selector
	}

	RandomizeSpreeModifiers.id_to_class = {}

	RandomizeSpreeModifiers.queues = {}
	RandomizeSpreeModifiers.queues.loud = Queue:new{size = 1,i = 1}
	RandomizeSpreeModifiers.queues.stealth = Queue:new{size = 1,i = 1}
	RandomizeSpreeModifiers.queues.forced = Queue:new{size = 1,i = 1}
	RandomizeSpreeModifiers.queues.current = "forced"

	tweak_data.crime_spree.modifiers.forced = {} -- Removes the non-repeating forced modifiers as they are not needed, and they could screw with mods that add new repeated modifiers

	function RandomizeSpreeModifiers:load()
		local file = io.open(self._save_path, "r")
		if not file then return end
		local seed = tonumber(file:read("*l"))
		RandomizeSpreeModifiers.queues.loud:decode_csv(file:read("*l"))
		RandomizeSpreeModifiers.queues.stealth:decode_csv(file:read("*l"))
		RandomizeSpreeModifiers.queues.forced:decode_csv(file:read("*l"))
		if debug then log("RSM >> loaded seed "..tostring(seed)) end
		RandomNumber:set_seed(seed)
		file:close()

		if debug then
			log("RSM STATE: ")
			log("  " .. string.format("%d",seed))
			log("  loud:	" .. RandomizeSpreeModifiers.queues.loud:encode_csv())
			log("  stealth:" .. RandomizeSpreeModifiers.queues.stealth:encode_csv())
			log("  forced:	" .. RandomizeSpreeModifiers.queues.forced:encode_csv())
		end
	end

	function RandomizeSpreeModifiers:save()
		local file = io.open(self._save_path, "w")
		if file then
			file:write(string.format("%d\n",RandomNumber:get_seed()))
			file:write(RandomizeSpreeModifiers.queues.loud:encode_csv() .. "\n")
			file:write(RandomizeSpreeModifiers.queues.stealth:encode_csv() .. "\n")
			file:write(RandomizeSpreeModifiers.queues.forced:encode_csv() .. "\n")
		end
		file:close()
	end

	function RandomizeSpreeModifiers:get_random(x)
		return (RandomNumber:get_random_32()%x)+1
	end

end

Hooks:OverrideFunction(CrimeSpreeManager, "_get_modifiers", function(self, table_name, max_count, add_repeating)
	--hotreload init
	if debug then log("RSM >> size " .. tostring(RandomizeSpreeModifiers.settings.loud_size) .. tostring(RandomizeSpreeModifiers.settings.stealth_size) .. tostring(RandomizeSpreeModifiers.settings.forced_size)) end
	RandomizeSpreeModifiers.queues.loud.size = RandomizeSpreeModifiers.settings.loud_size - 1
	RandomizeSpreeModifiers.queues.stealth.size = RandomizeSpreeModifiers.settings.stealth_size - 1
	RandomizeSpreeModifiers.queues.forced.size = RandomizeSpreeModifiers.settings.forced_size - 1
	RandomizeSpreeModifiers.queues.current = table_name

	local temp_seed = RandomNumber:get_seed()
	if debug then log("RSM >> temp seed "..tostring(temp_seed)) end
	local modifiers = {}
	local default_modifier_level = tweak_data.crime_spree.modifier_levels[table_name] or 0
	local modifiers_table = {}
	-- create a shallow copy of modifiers table
	for _, v in ipairs(tweak_data.crime_spree.modifiers[table_name]) do
		--very hacky solution for searching by id
		if not RandomizeSpreeModifiers.id_to_class[v.id] then RandomizeSpreeModifiers.id_to_class[v.id] = v.class end

		local contains, prerequisite = false, true
		if v.prerequisite then prerequisite = false end
		for _, modifier_data in ipairs(self:server_active_modifiers()) do
			if modifier_data.id == v.id then
				contains = true
				break
			end
			if modifier_data.id == v.prerequisite then
				prerequisite = true
			end
		end
		if not contains and prerequisite then
			table.insert(modifiers_table,v) end
	end
	-- add_repeating is ignored for future mod compatability and because it does not matter in vanilla if made smart
	if tweak_data.crime_spree.repeating_modifiers[table_name] then
		for i=1,#tweak_data.crime_spree.repeating_modifiers[table_name] do
			local v = tweak_data.crime_spree.repeating_modifiers[table_name][i]

			if not RandomizeSpreeModifiers.id_to_class[v.id] then RandomizeSpreeModifiers.id_to_class[v.id] = v.class end

			local prerequisite = true
			if v.prerequisite then prerequisite = false end
			for _, modifier_data in ipairs(self:server_active_modifiers()) do
				if modifier_data.id == v.prerequisite then prerequisite = true end
			end
			if prerequisite then modifiers_table[#modifiers_table+1] = v end
			if debug then log("RSM REPEAT " .. modifiers_table[#modifiers_table].id) end
		end
	end

	local erase = {}
	for i,v in ipairs(modifiers_table) do
		if #erase >= #modifiers_table-1 then break end
		if RandomizeSpreeModifiers.queues[table_name]:contains(v.class) then
			if debug then log("RSM REMOVE " .. tostring(v.class) .. " " .. tostring(i)) end
			table.insert(erase,i)
		end
	end
	for i = #erase,1,-1 do
		table.remove(modifiers_table,erase[i])
	end

	if debug then log("RSM " .. table_name .. " " .. #modifiers_table) end
	if not modifiers_table or not modifiers_table[1] then
		Application:error("Can not get modifiers from table as there is no starting modifier: ", table_name)
		return {}
	end

	if RandomizeSpreeModifiers.settings[table_name] then
		while max_count > #modifiers and #modifiers_table > 0 do
			local id = RandomizeSpreeModifiers:get_random(#modifiers_table)
			if debug then log("RSM " .. modifiers_table[id].id) end
			table.insert(modifiers, modifiers_table[id])
			table.remove(modifiers_table, id)
		end
	else
		for _, modifier in ipairs(modifiers_table) do
			table.insert(modifiers, modifier)
			if max_count <= #modifiers then
				break
			end
		end

		if add_repeating then
			local diff = max_count - #modifiers
			if diff > 0 then
				for i = 1, diff do
					local idx = i % #modifiers_table + 1
					local new_mod = deep_clone(modifiers_table[idx])
					new_mod.id = new_mod.id .. tostring(math.floor(self:server_spree_level() / new_mod.level) * i)
					if debug then log("RSM ADD " .. new_mod.id) end
					table.insert(modifiers, new_mod)
				end
			end
		end
	end
	RandomNumber:set_seed(temp_seed)
	return modifiers
end)

Hooks:PostHook(CrimeSpreeManager, "load", "modify_tweakdata_on_load", function (self, version)
	if debug then log("RSM >> load") end
	RandomizeSpreeModifiers:load()
end)

Hooks:PostHook(CrimeSpreeManager, "select_modifier", "randomize_on_select_modifier", function (self, modifier_id)
	if debug then log("RSM >> save select") end
	--but that hacky solution allows to select for similiar modifiers when removing them
	RandomizeSpreeModifiers.queues[RandomizeSpreeModifiers.queues.current or "forced"]:push(RandomizeSpreeModifiers.id_to_class[modifier_id])
	RandomNumber:get_random_32()
	RandomizeSpreeModifiers:save()
end)

Hooks:PostHook(CrimeSpreeManager, "start_crime_spree", "randomize_on_start_crime_spree", function (self, version)
	if debug then log("RSM >> save start") end
	RandomNumber:get_random_32()
	RandomizeSpreeModifiers:save()
end)

Hooks:PostHook(CrimeSpreeManager, "reset_crime_spree", "reset_queues_reset_crime_spree", function (self)
	if debug then log("RSM >> reset") end
	RandomizeSpreeModifiers.queues.loud:clear()
	RandomizeSpreeModifiers.queues.stealth:clear()
	RandomizeSpreeModifiers.queues.forced:clear()
	RandomizeSpreeModifiers.queues.current = ""
end)

Hooks:Add("MenuManagerBuildCustomMenus","MenuManagerBuildCustomMenusRSM", function (menu_manager, nodes)
	AutoMenuBuilder:load_settings(RandomizeSpreeModifiers.settings, "RandomizeSpreeModifiersSettings")
	AutoMenuBuilder:create_menu_from_table(nodes, RandomizeSpreeModifiers.settings, "RandomizeSpreeModifiersSettings", "blt_options", RandomizeSpreeModifiers.values)
end)

Hooks:Add("LocalizationManagerPostInit", "LocalizationManagerPostInitRSM", function (loc)
	loc:add_localized_strings({
		["menu_RandomizeSpreeModifiersSettings"] = "Randomize Spree Modifiers",
		["menu_RSM_0"] = "0",
		["menu_RSM_1"] = "1",
		["menu_RSM_2"] = "2",
		["menu_RSM_3"] = "3",
		["menu_RSM_4"] = "4",
		["menu_RSM_5"] = "5",
		["menu_RSM_6"] = "6",
		["menu_RSM_7"] = "7",
	})
end)
