local M = {}

local state_file = vim.fn.expand("~/.local/state/org-notify.sent")
local notification_window = 90

local function read_sent()
  local sent = {}
  local file = io.open(state_file, "r")
  if not file then
    return sent
  end
  for key in file:lines() do
    sent[key] = true
  end
  file:close()
  return sent
end

local function write_sent(sent)
  vim.fn.mkdir(vim.fn.fnamemodify(state_file, ":h"), "p")
  local file = assert(io.open(state_file, "w"))
  for key in pairs(sent) do
    file:write(key, "\n")
  end
  file:close()
end

local function escape_applescript(value)
  return value:gsub("\\", "\\\\"):gsub('"', '\\"')
end

local function notify(title, message)
  local script = ('display notification "%s" with title "%s"'):format(
    escape_applescript(message),
    escape_applescript(title)
  )
  vim.fn.system({ "osascript", "-e", script })
end

local function walk(headlines, result)
  for _, headline in ipairs(headlines) do
    if (headline.todo_value == "TODO" or headline.todo_value == "PROGRESS")
        and not headline.is_archived
        and headline.scheduled then
      result[#result + 1] = headline
    end
    walk(headline.headlines, result)
  end
end

local function due_timestamp(date, now)
  if not date then
    return nil
  end
  if date:has_time() then
    return date.timestamp
  end
  -- Date-only schedules are treated as due at 09:00 local time.
  local day = date:format("%Y-%m-%d")
  return vim.fn.strptime("%Y-%m-%d %H:%M", day .. " 09:00")
end

function M.run()
  if vim.fn.executable("osascript") ~= 1 then
    vim.notify("org-notify requires macOS", vim.log.levels.ERROR)
    return
  end

  -- orgmode is filetype-lazy, so explicitly load it for headless execution.
  require("lazy").load({ plugins = { "orgmode" } })
  local org = require("orgmode")
  org.files:ensure_loaded()

  local now = os.time()
  local scheduled = {}
  for _, file in ipairs(require("orgmode.api").load()) do
    walk(file.headlines, scheduled)
  end

  local sent = read_sent()
  for _, headline in ipairs(scheduled) do
    local timestamp = due_timestamp(headline.scheduled, now)
    if timestamp and math.abs(timestamp - now) <= notification_window then
      local key = table.concat({ headline.file.filename, headline.position.start_line, timestamp }, ":")
      if not sent[key] then
        notify("Org " .. headline.todo_value:lower(), headline.title)
        sent[key] = true
      end
    end
  end

  -- Keep the duplicate-prevention file bounded while retaining recent keys.
  for key in pairs(sent) do
    local timestamp = tonumber(key:match(":(%d+)$"))
    if timestamp and timestamp < now - (7 * 24 * 60 * 60) then
      sent[key] = nil
    end
  end
  write_sent(sent)
end

return M
