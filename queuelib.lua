Queue = Queue or {size = 1, i = 1, max_size = 7}

function Queue:push(item)
	if self.size == 0 then return end
	self[self.i] = item
	self.i = self.i + 1
	if self.i > self.size then self.i = 1 end
end

function Queue:contains(item)
	for i = 1,self.size do
		if self[i] and self[i] == item then return true end
	end
	return false
end

function Queue:clear()
	for i = 1,self.max_size do
		self[i] = nil
	end
end

function Queue:encode_csv()
	local ret = ""
	ret = ret .. tostring(self.size) .. "," .. tostring(self.i) .. ","
	for i = 1,self.size do
		if self[i] then ret = ret .. tostring(self[i]) end
		ret = ret .. ","
	end
	return ret
end

function Queue:decode_csv(csvstring)
	log("Queue: " .. (csvstring or "nil"))
	if not csvstring then return end
	local iter = string.gmatch(csvstring,"(.-),")
	self.size = tonumber(iter() or self.size)
	self.i = tonumber(iter() or self.i)
	local i = 1
	for j in iter do
		self[i] = j
		i = i + 1
	end
end

function Queue:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self
	return o
end
