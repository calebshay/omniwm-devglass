-- Stand-in for the omniwm.l10n API that newer OmniWM builds removed: English strings only, with the Foundation
-- placeholders (%lld, %@) translated to Luau string.format ones.
return function(key: string, ...: any): string
    if select("#", ...) == 0 then
        return key
    end
    local fmt = string.gsub(string.gsub(key, "%%lld", "%%d"), "%%@", "%%s")
    return string.format(fmt, ...)
end
