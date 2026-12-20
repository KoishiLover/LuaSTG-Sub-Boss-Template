AshiyaYuki = {}
---一些辅助函数
local function smooth(t)
    return t * t * (3-2*t)
end

local function phase(t,a,b)
    return max(0, min(1, (t-a)/(b-a)))
end

local function ease_out_quad(t)
    return 1 - (1-t)^2
end
---

local star = "hatta.boss_appear.star"
local glow = "hatta.boss_appear.grow"
local ring = "hatta.boss_appear.ring"
CopyImage(star,"parimg5")
CopyImage(glow,"parimg1")
CopyImage(ring,"boss_shockwave")

local gather_end = 0.42
local boss_appear_effect = Class(object)

function boss_appear_effect:init(master,rgb)
    self.master = master 
    self.x = master.x 
    self.y = master.y
    self.layer = master.layer+0.5
    self.bound = false 
    self.progress = 0
    self.rgb = rgb
end

local function finish_appearance(master)
    master.hscale, master.vscale = master.scale, master.scale
    master.aura_scale, master.aura_alpha = 1, 128
    boss.SetUIDisplay(master,true,true,true,true,true,true)
    boss.show_aura(master,true)
    master.group = GROUP_ENEMY
end

function boss_appear_effect:frame()
    local master = self.master
    if not IsValid(master) then
        Del(self)
        return
    end

    if self.move then
        -- 移动卡结束时 THlib 会清空 Boss 的 task，聚集进度由特效自己维护。
        self.progress = gather_end * math.min((self.timer + 1) / self.move.t, 1)
        if master.is_combat then
            -- 目标卡没有挂 beforeSpell，已开始战斗，不能让 Boss 一直隐身。
            master.appear = true
            master.gather_effect = nil
            finish_appearance(master)
            Del(self)
        end
    elseif self.card ~= master.current_card then
        Del(self)
    end
end

function boss_appear_effect:render()
    local p = self.progress

    local ir = 108
    local br = 136

    local gather = smooth(phase(p,0,gather_end))
    local burst = phase(p,gather_end,1) 

    local r = ir * (1-gather) + br * ease_out_quad(burst) 
    local count = 36

    local fade_in = phase(p,0,0.12)
    local fade_out = 1 - burst
    local frequency = 3

    local red,green,blue=unpack(self.rgb)

    local light = sin(180*phase(p,0,2*gather_end))
    SetImageState(ring,"mul+add",Color(190*light, red, green, blue))
    Render(ring,self.x,self.y,0,r/128)

    SetImageState(glow,"mul+add",Color(170*light^2, red, green, blue))
    Render(glow, self.x, self.y, 0,0.2+4*light)

    for i = 0 ,count-1 do 
        local seed = (i * 0.618034) % 1
        local muki = (i%2==0 and 1) or -1
        local ba = i* 137.508

        local angle = ba + muki *(135 * gather + 50 * burst)
        local fr = r *(0.55 + 0.65 * seed)
        local px = self.x + fr * cos(angle) 
        local py = self.y + fr * sin(angle)

        local pulse = 0.7 + 0.3 *cos(360*frequency*p + i * 71)
        local alpha = 240 * fade_in * fade_out * pulse 
        local size = (0.18+0.29*seed)*pulse

        SetImageState(glow ,"mul+add",Color(alpha*0.65,unpack(self.rgb)))
        Render(glow,px,py,0,size*2)

        SetImageState(star ,"mul+add",Color(alpha,(red+255)/2,(green+255)/2,(blue+255)/2))
        Render(star, px, py ,45+90*p, size)
    end
end

---boss登场
function AshiyaYuki.boss_init(self,scale)
    self.scale = scale or 1
    self.vscale = 0
    self.hscale = 0
    boss.SetUIDisplay(self,false,false,false,false,true,false)
    boss.show_aura(self,false)
    self.aura_alpha = 0
    self.aura_alpha_d = 0
    self.aura_scale = 0
    self.group = GROUP_GHOST
    self.appear = false

    -- 只接管符卡调试和练习自动添加的首张移动卡。构造函数中不等待。
    local move = self.current_card
    if ext.sc_pr and move and move.is_move and move.x == 0 and move.y == 144
        and move.t == 60 and (move.m == MOVE_NORMAL or move.m == MOVE_DECEL) then
        local effect = New(boss_appear_effect, self, {255, 160, 210})
        effect.x, effect.y = move.x, move.y
        effect.move = move
        self.gather_effect = effect
        PlaySound("ch02", 0.25, move.x / 256)
    end
end

---@param x number | nil 登场位置 
---@param y number | nil 登场位置
---@param t integer| nil 本次演出时长，默认完整登场 120 帧，已提前聚集时剩余 60 帧
---@param r number | nil 特效颜色
---@param g number | nil 特效颜色
---@param b number | nil 特效颜色
function AshiyaYuki.boss_appear(self,x,y,t,r,g,b)
    ---出现过则跳过
    if self.appear then 
        return 
    end
    self.appear = true 

    self.x, self.y = x or 0, y or 144
    local rgb = {r or 255, g or 160, b or 210}
    local effect = self.gather_effect
    local early = effect and IsValid(effect)
    self.gather_effect = nil
    if early then
        -- 聚集已完成，沿用同一个对象；显形时才开始放大 Boss。
        self.group = GROUP_GHOST
        effect.move = nil
        effect.x, effect.y, effect.rgb = self.x, self.y, rgb
    else
        effect = New(boss_appear_effect, self, rgb)
        PlaySound("ch02", 0.25, self.x / 256)
    end
    effect.card = self.current_card

    local frames = math.max(2, math.floor(t or (early and 60 or 120)))
    for i = 0, frames - 1 do
        if not IsValid(effect) or self.current_card ~= effect.card then return end
        local p = i / (frames - 1)
        effect.progress = early and (gather_end + (1 - gather_end) * p) or p
        if early then p = 0.25 + 0.75 * p end

        local grow = smooth(phase(p,0.25,0.52))
        local back = smooth(phase(p,0.52,0.75))
        local scale = 1.09*grow - 0.09*back
        self.hscale = self.scale*scale 
        self.vscale = self.scale*scale 
        self.aura_scale = smooth(phase(p,0.25,0.75))
        self.aura_alpha = 128 * smooth(phase(p,0.35,0.75))
        task.Wait(1)
    end

    finish_appearance(self)
    if IsValid(effect) then Del(effect) end
end

function AshiyaYuki.boss_before_spell(self,x,y,t,r,g,b)
    if ext.sc_pr then 
        AshiyaYuki.boss_appear(self,x,y,t,r,g,b)
    end
end

---@param mode 0|1 0:留在原地 , 1:移动到指定位置
---@param x number?
---@param y number?
---@param t integer? 移动时间，默认为60
function AshiyaYuki.boss_start_spell(self,mode,x,y,t)
    local frames = t or 60
    if mode == 1 then 
        task.MoveTo(x,y,frames,MOVE_ACC_DEC)
    else
        task.Wait(frames)
    end
    task.Wait(60)
end
