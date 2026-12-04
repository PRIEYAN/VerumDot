-- Small JSON codec for the rice's data boundaries. No evaluation of input.
local M = { null = {} }
local array_mt = {}
local function unicode(code)
    if code<128 then return string.char(code) end
    if code<2048 then return string.char(192+math.floor(code/64),128+code%64) end
    if code<65536 then return string.char(224+math.floor(code/4096),128+math.floor(code/64)%64,128+code%64) end
    return string.char(240+math.floor(code/262144),128+math.floor(code/4096)%64,128+math.floor(code/64)%64,128+code%64)
end
M.utf8=unicode
function M.array(value) return setmetatable(value or {}, array_mt) end
local escapes = { ['"']='\\"', ['\\']='\\\\', ['\b']='\\b', ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t' }
local function quote(s)
    return '"' .. s:gsub('[%z\1-\31\\"]', function(c)
        return escapes[c] or string.format('\\u%04x', c:byte())
    end) .. '"'
end
function M.encode(value)
    local seen = {}
    local function encode(v)
        if v == M.null or v == nil then return 'null' end
        local kind = type(v)
        if kind == 'string' then return quote(v) end
        if kind == 'boolean' then return tostring(v) end
        if kind == 'number' then
            assert(v == v and v ~= math.huge and v ~= -math.huge, 'non-finite JSON number')
            return tostring(v)
        end
        assert(kind == 'table' and not seen[v], 'invalid or circular JSON value')
        seen[v] = true
        local out, array = {}, getmetatable(v) == array_mt or #v > 0
        if array then
            for i=1,#v do out[#out+1] = encode(v[i]) end
        else
            local keys = {}
            for k in pairs(v) do assert(type(k)=='string', 'JSON object keys must be strings'); keys[#keys+1]=k end
            table.sort(keys)
            for _, k in ipairs(keys) do out[#out+1] = quote(k)..':'..encode(v[k]) end
        end
        seen[v] = nil
        return (array and '[' or '{') .. table.concat(out, ',') .. (array and ']' or '}')
    end
    return encode(value)
end
function M.decode(text)
    assert(type(text)=='string', 'JSON input must be text')
    local pos, depth = 1, 0
    local function skip() local _, last=text:find('^[ \t\r\n]*',pos); pos=(last or pos-1)+1 end
    local function char() return text:sub(pos,pos) end
    local function string_value()
        pos=pos+1
        local out={}
        while pos<=#text do
            local c=char(); pos=pos+1
            if c=='"' then return table.concat(out) end
            if c=='\\' then
                local e=char(); pos=pos+1
                local plain={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
                if plain[e] then c=plain[e]
                elseif e=='u' then
                    local hex=text:sub(pos,pos+3); assert(hex:match('^%x%x%x%x$'),'invalid Unicode escape');pos=pos+4
                    local code=tonumber(hex,16)
                    if code>=0xD800 and code<=0xDBFF then
                        assert(text:sub(pos,pos+1)=='\\u','missing low surrogate');pos=pos+2
                        local lowhex=text:sub(pos,pos+3);assert(lowhex:match('^%x%x%x%x$'),'invalid surrogate');pos=pos+4
                        local low=tonumber(lowhex,16); assert(low>=0xDC00 and low<=0xDFFF,'invalid low surrogate')
                        code=0x10000+(code-0xD800)*0x400+low-0xDC00
                    else assert(code<0xDC00 or code>0xDFFF,'unexpected low surrogate') end
                    c=unicode(code)
                else error('invalid JSON escape') end
            else assert(c:byte()>=32,'unescaped control character') end
            out[#out+1]=c
        end
        error('unterminated JSON string')
    end
    local parse
    parse=function()
        skip(); depth=depth+1; assert(depth<=128,'JSON nesting too deep')
        local c, result=char()
        if c=='"' then result=string_value()
        elseif c=='{' or c=='[' then
            local object=c=='{'; result=object and {} or M.array();pos=pos+1;skip()
            local closing=object and '}' or ']'
            if char()~=closing then
                while true do
                    local key
                    if object then
                        assert(char()=='"','expected JSON object key');key=string_value();skip()
                        assert(char()==':','expected colon');pos=pos+1
                    else key=#result+1 end
                    result[key]=parse();skip()
                    if char()==closing then break end
                    assert(char()==',','expected comma');pos=pos+1;skip()
                end
            end
            pos=pos+1
        elseif text:sub(pos,pos+3)=='true' then result=true;pos=pos+4
        elseif text:sub(pos,pos+4)=='false' then result=false;pos=pos+5
        elseif text:sub(pos,pos+3)=='null' then result=M.null;pos=pos+4
        else
            local start=pos
            if char()=='-' then pos=pos+1 end
            if char()=='0' then pos=pos+1
            else assert(char():match('[1-9]'),'expected JSON value');repeat pos=pos+1 until not char():match('%d') end
            if char()=='.' then pos=pos+1;assert(char():match('%d'),'invalid fraction');repeat pos=pos+1 until not char():match('%d') end
            if char():match('[eE]') then
                pos=pos+1;if char():match('[+-]') then pos=pos+1 end
                assert(char():match('%d'),'invalid exponent');repeat pos=pos+1 until not char():match('%d')
            end
            result=assert(tonumber(text:sub(start,pos-1)),'invalid JSON number')
            assert(result~=math.huge and result~=-math.huge,'JSON number out of range')
        end
        depth=depth-1;return result
    end
    local result=parse();skip();assert(pos>#text,'trailing JSON data');return result
end
return M
