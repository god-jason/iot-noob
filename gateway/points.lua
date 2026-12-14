--- 点位相关处理
-- @module points
local points = {}

local log = iot.logger("points")

-- 数据点类型
local features = {
    bool = {
        byte = 1,
        word = 1,
        pack = "b"
    },
    boolean = {
        byte = 1,
        word = 1,
        pack = "b"
    }, -- 按位去读
    char = {
        byte = 1,
        word = 1,
        pack = "c"
    },
    byte = {
        byte = 1,
        word = 1,
        pack = "b"
    },
    int8 = {
        byte = 1,
        word = 1,
        pack = "c"
    },
    uint8 = {
        byte = 1,
        word = 1,
        pack = "b"
    },
    short = {
        byte = 2,
        word = 1,
        pack = "h"
    },
    word = {
        byte = 2,
        word = 1,
        pack = "H"
    },
    int16 = {
        byte = 2,
        word = 1,
        pack = "h"
    },
    uint16 = {
        byte = 2,
        word = 1,
        pack = "H"
    },
    qword = {
        byte = 4,
        word = 2,
        pack = "I"
    },
    int = {
        byte = 4,
        word = 2,
        pack = "i"
    },
    uint = {
        byte = 4,
        word = 2,
        pack = "I"
    },
    int32 = {
        byte = 4,
        word = 2,
        pack = "i"
    },
    uint32 = {
        byte = 4,
        word = 2,
        pack = "I"
    },
    int64 = {
        byte = 8,
        word = 4,
        pack = "l"
    },
    uint64 = {
        byte = 8,
        word = 4,
        pack = "L"
    },
    float = {
        byte = 4,
        word = 2,
        pack = "f"
    },
    float32 = {
        byte = 4,
        word = 2,
        pack = "f"
    },
    double = {
        byte = 8,
        word = 4,
        pack = "d"
    },
    float64 = {
        byte = 8,
        word = 4,
        pack = "d"
    }
}

-- 查找枚举索引
function points.findEnumIndex(point, value)
    if point.enumerations and #point.enumerations > 0 then
        for _, enum in ipairs(point.enumerations) do
            if enum.value == "true" then
                if value == true or value == 1 then
                    return true, enum.index
                end
            end
            if enum.value == "false" then
                if value == false or value == 0 then
                    return true, enum.index
                end
            end
            if enum.value == value then
                return true, enum.index
            end
        end
    end
    return false, value
end

-- 查找枚举值
function points.findEnumValue(point, value)
    if point.enumerations and #point.enumerations > 0 then
        for _, enum in ipairs(point.enumerations) do
            if enum.index == value then
                if enum.value == "true" then
                    return true, true
                end
                if enum.value == "false" then
                    return true, false
                end
                return true, enum.value
            end
        end
    end
    return false, value
end

---点位信息
-- @param type string 点位类型
-- @return table
function points.feature(type)
    return features[type]
end

---解析位数据
-- @param point table 点位信息
-- @param data string 数据
-- @param address integer 数据地址
-- @return boolean
-- @return any
function points.parseBit(point, data, address)
    -- log.info("parseBit", point, #data, address)
    local offset = point.address - address
    local cursor = math.floor(offset / 8) + 1
    if #data <= cursor then
        log.error("parseBit over index")
        return false, "索引溢出"
    end
    local byte = string.byte(data, cursor)
    local value = bit.isSet(byte, offset % 8 + 1)
    return true, value
end

---解析字数据
-- @param point table 点位信息
-- @param data string 数据
-- @param address integer 数据地址
-- @return boolean
-- @return any
function points.parseWord(point, data, address)
    -- log.info("parseWord", point.name, point.address, #data, address)
    local feature = features[point.type]
    if not feature then
        log.error("parseWord unkown type", point.type)
        return false, "未知数据类型" .. point.type
    end

    local cursor = (point.address - address) * 2 + 1 -- lua索引从1开始...
    if #data <= cursor then
        log.error("parseWord over index")
        return false, "未知数据类型" .. point.type
    end

    -- 解码数据
    local be = point.le and "<" or ">"
    local pk = feature.pack
    local buf = string.sub(data, cursor)

    -- 字序，以支持CDAB的字序
    if feature.word > 1 and point.swap then
        local bs = {}
        -- for i = #buf, 1, -2 do
        --     table.insert(bs, string.sub(buf, i, i + 1))
        -- end
        for i = 1, feature.word*2, 2 do
            table.insert(bs, 1, string.sub(buf, i, i + 1))
        end
        buf = table.concat(bs)
    end

    -- 使用unpack解码数据
    local _, value = iot.unpack(buf, be .. pk)

    -- 枚举
    local ret
    ret, value = points.findEnumValue(point, value)
    if ret then
        return true, value
    end

    -- 倍率
    if point.rate ~= nil and point.rate ~= 0 and point.rate ~= 1 then
        value = value * point.rate
    end
    -- 校准
    if point.correct ~= nil and point.correct ~= 0 then
        value = value + point.correct
    end

    return true, value
end

---解析数据
-- @param point table 点位信息
-- @param data string 数据
-- @param address integer 数据地址
-- @return boolean
-- @return any
function points.parse(point, data, address)
    local feature = features[point.type]
    if not feature then
        log.error("parse unkown type", point.type)
        return false, "未知数据类型" .. point.type
    end

    local cursor = point.address - address + 1 -- lua索引从1开始...
    if #data <= cursor then
        log.error("parse over index")
        return false, "索引溢出"
    end

    -- 解码数据
    local be = point.le and "<" or ">"
    local pk = feature.pack
    local buf = string.sub(data, cursor)
    local _, value = iot.unpack(buf, be .. pk)

    -- 枚举
    -- 枚举
    local ret
    ret, value = points.findEnumValue(point, value)
    if ret then
        return true, value
    end

    -- 倍率
    if point.rate ~= nil and point.rate ~= 0 and point.rate ~= 1 then
        value = value * point.rate
    end
    -- 校准
    if point.correct ~= nil and point.correct ~= 0 then
        value = value + point.correct
    end

    return true, value
end

---编码数据
-- @param point table 点位信息
-- @param value any 数据
-- @return boolean 成功与否
-- @return string|nil
function points.encode(point, value)
    local feature = features[point.type]
    if not feature then
        log.error("encode unkown type", point.type)
        return false, "未知类型" .. point.type
    end

    -- 枚举
    local ret
    ret, value = points.findEnumIndex(point, value)

    -- 非枚举
    if not ret then
        -- 校准
        if point.correct ~= nil and point.correct ~= 0 then
            value = value - point.correct
        end
        -- 倍率
        if point.rate ~= nil and point.rate ~= 0 and point.rate ~= 1 then
            value = value / point.rate
        end
    end

    local be = point.le and "<" or ">"
    local pk = feature.pack
    local data = iot.pack(be .. pk, value)
    return true, data
end

return points
