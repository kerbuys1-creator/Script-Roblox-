-- ДИАГНОСТИЧЕСКИЙ ЗАГРУЗЧИК АРХАНГЕЛ
-- покажет в консоли Delta, на каком шаге падает запуск
local url = "https://raw.githubusercontent.com/kerbuys1-creator/Script-Roblox-/refs/heads/main/mm2.lua"

print("=== АРХАНГЕЛ: диагностика запуска ===")

local ok, err = pcall(function()
    print("[1] запрашиваю файл с GitHub...")
    local src = game:HttpGet(url)
    print("[2] скачал, байт: " .. tostring(#src))
    print("[3] начало файла: " .. tostring(src:sub(1, 60)))
    local fn = loadstring(src)
    if not fn then
        error("[4] файл НЕ компилируется (loadstring вернул nil)")
    end
    print("[4] скомпилировался, запускаю...")
    fn()
    print("[5] скрипт завершился без ошибок")
end)

if ok then
    print("=== OK: если меню не видно, но [5] есть — смотри уведомления сверху экрана ===")
else
    print("=== ПРОВАЛ, текст ошибки: ===")
    print(tostring(err))
end
