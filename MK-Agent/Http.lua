-- Http.lua
-- Unified HTTP helper for MK-Agent.
-- Detects executor request APIs and falls back to HttpService.
-- This module returns a table and does nothing on load.

local Http = {}

local HttpService = game:GetService("HttpService")

Http._cleanup = nil
Http._requestFn = nil
Http._requestName = ""

local function detectRequestFn()
	local candidates = {}
	local okSyn, synTbl = pcall(function()
		return syn
	end)
	if okSyn and type(synTbl) == "table" then
		table.insert(candidates, { name = "syn.request", fn = synTbl.request })
		table.insert(candidates, { name = "syn.http_request", fn = synTbl.http_request })
	end
	local okG, g = pcall(function()
		return getgenv()
	end)
	if okG and type(g) == "table" then
		table.insert(candidates, { name = "getgenv.request", fn = g.request })
		table.insert(candidates, { name = "getgenv.http_request", fn = g.http_request })
	end
	local globals = {
		{ name = "request", fn = request },
		{ name = "http_request", fn = http_request },
		{ name = "http.request", fn = nil },
		{ name = "fluxus.request", fn = nil },
	}
	local okHttp, httpTbl = pcall(function()
		return http
	end)
	if okHttp and type(httpTbl) == "table" then
		globals[3].fn = httpTbl.request
	end
	local okFlux, fluxTbl = pcall(function()
		return fluxus
	end)
	if okFlux and type(fluxTbl) == "table" then
		globals[4].fn = fluxTbl.request
	end
	for _, c in ipairs(globals) do
		table.insert(candidates, c)
	end
	for _, c in ipairs(candidates) do
		if type(c.fn) == "function" then
			return c.fn, c.name
		end
	end
	return nil, ""
end

function Http.Init(cleanup)
	Http._cleanup = cleanup
	Http._requestFn, Http._requestName = detectRequestFn()
	return Http
end

function Http.GetRequestName()
	return Http._requestName
end

function Http.HasExecutorRequest()
	return Http._requestFn ~= nil
end

function Http.Request(opts)
	if type(opts) ~= "table" or type(opts.url) ~= "string" or opts.url == "" then
		return { success = false, status = 0, body = "", error = "Invalid URL." }
	end
	local method = opts.method or "GET"
	local headers = opts.headers or {}
	local body = opts.body
	local timeout = opts.timeout or 30
	if Http._requestFn ~= nil then
		local payload = {
			Url = opts.url,
			Method = method,
			Headers = headers,
			Body = body,
		}
		if timeout ~= nil then
			payload.Timeout = timeout
		end
		local ok, res = pcall(function()
			return Http._requestFn(payload)
		end)
		if not ok then
			return { success = false, status = 0, body = "", error = tostring(res) }
		end
		if type(res) ~= "table" then
			return { success = false, status = 0, body = "", error = "Empty response from executor HTTP." }
		end
		local status = res.StatusCode or res.Status or 0
		local respBody = res.Body or res.body or ""
		if type(respBody) ~= "string" then
			respBody = tostring(respBody)
		end
		local success = status >= 200 and status < 300
		local err = nil
		if not success then
			err = "HTTP " .. tostring(status)
		end
		return { success = success, status = status, body = respBody, headers = res.Headers or {}, error = err }
	end
	local ok, res = pcall(function()
		local reqOpts = {
			Url = opts.url,
			Method = method,
			Headers = headers,
		}
		if body ~= nil then
			reqOpts.Body = body
		end
		return HttpService:RequestAsync(reqOpts)
	end)
	if not ok then
		return { success = false, status = 0, body = "", error = tostring(res) }
	end
	local status = 200
	local respBody = ""
	if type(res) == "table" then
		status = res.StatusCode or 200
		respBody = res.Body or ""
		if type(respBody) ~= "string" then
			respBody = tostring(respBody)
		end
	end
	local success = status >= 200 and status < 300
	local err = nil
	if not success then
		err = "HTTP " .. tostring(status)
	end
	return { success = success, status = status, body = respBody, headers = {}, error = err }
end

function Http.Get(url, headers)
	return Http.Request({ url = url, method = "GET", headers = headers or {}, timeout = 30 })
end

function Http.PostJson(url, headers, tbl)
	local ok, raw = pcall(function()
		return HttpService:JSONEncode(tbl)
	end)
	if not ok then
		return { success = false, status = 0, body = "", error = "JSON encode failed: " .. tostring(raw) }
	end
	local h = {}
	for k, v in pairs(headers or {}) do
		h[k] = v
	end
	h["Content-Type"] = "application/json"
	return Http.Request({ url = url, method = "POST", headers = h, body = raw, timeout = 60 })
end

function Http.TryDecodeJson(text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if ok then
		return decoded
	end
	return nil
end

return Http
