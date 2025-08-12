local love = require("love")
local lg = love.graphics

local resolutionHandler = {
  config = {
    width = 320,
    height = 180,
    fullscreen = false,
    pixelperfect = true,
    letterbox = true,
    filter = 'nearest',
    scale_integer = true,
    centered = true,
    canvas_settings = nil,
  },

  _canvas = nil,
  _scaleX = 1,
  _scaleY = 1,
  _offsetX = 0,
  _offsetY = 0,
  _winW = 0,
  _winH = 0,
  _shader = nil,
  _presentShader = nil,
}

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

local function recreateCanvas(self)
  local cfg = self.config
  local cs = cfg.canvas_settings or {format = "rgba8"}
  local ok, canvas = pcall(lg.newCanvas, cfg.width, cfg.height, cs)
  if not ok then error("Failed creating canvas: " .. tostring(canvas)) end
  self._canvas = canvas
  local f = cfg.filter or (cfg.pixelperfect and 'nearest' or 'linear')
  self._canvas:setFilter(f, f)
end

local function recalc(self, winW, winH)
  local cfg = self.config
  self._winW = winW or lg.getWidth()
  self._winH = winH or lg.getHeight()

  local sx = self._winW / cfg.width
  local sy = self._winH / cfg.height

  if cfg.letterbox then
    local s = math.min(sx, sy)
    if cfg.pixelperfect and cfg.scale_integer then
      s = math.floor(s)
      if s < 1 then s = 1 end
    end
    self._scaleX = s
    self._scaleY = s
  else
    if cfg.pixelperfect and cfg.scale_integer then
      local ix = math.floor(sx); if ix < 1 then ix = 1 end
      local iy = math.floor(sy); if iy < 1 then iy = 1 end
      self._scaleX = ix; self._scaleY = iy
    else
      self._scaleX = sx
      self._scaleY = sy
    end
  end

  if cfg.centered then
    self._offsetX = math.floor((self._winW - cfg.width * self._scaleX) / 2 + 0.5)
    self._offsetY = math.floor((self._winH - cfg.height * self._scaleY) / 2 + 0.5)
  else
    self._offsetX = 0
    self._offsetY = 0
  end
end

function resolutionHandler.init(usercfg)
  usercfg = usercfg or {}
  for k,v in pairs(usercfg) do resolutionHandler.config[k] = v end
  recreateCanvas(resolutionHandler)
  resolutionHandler.resize(lg.getWidth(), lg.getHeight())
end

function resolutionHandler.resize(winW, winH)
  recalc(resolutionHandler, winW, winH)
end

function resolutionHandler.setFullscreen(state)
  state = not not state
  resolutionHandler.config.fullscreen = state
  local flags = {fullscreen = state, resizable = true}
  local w,h = love.window.getMode()
  love.window.setMode(w, h, flags)
  resolutionHandler.resize(lg.getWidth(), lg.getHeight())
end
function resolutionHandler.toggleFullscreen()
  resolutionHandler.setFullscreen(not resolutionHandler.config.fullscreen)
end

function resolutionHandler.setPixelPerfect(state)
  resolutionHandler.config.pixelperfect = state
  resolutionHandler.config.filter = state and 'nearest' or 'linear'
  if resolutionHandler._canvas then resolutionHandler._canvas:setFilter(resolutionHandler.config.filter, resolutionHandler.config.filter) end
  resolutionHandler.resize(lg.getWidth(), lg.getHeight())
end

function resolutionHandler.setLetterbox(state)
  resolutionHandler.config.letterbox = state
  resolutionHandler.resize(lg.getWidth(), lg.getHeight())
end

function resolutionHandler.setCanvasShader(shader)
  resolutionHandler._shader = shader
end
function resolutionHandler.setPresentShader(shader)
  resolutionHandler._presentShader = shader
end
function resolutionHandler.clearShaders()
  resolutionHandler._shader = nil
  resolutionHandler._presentShader = nil
end

function resolutionHandler.beginRender()
  lg.push()
  lg.setCanvas({resolutionHandler._canvas})
  lg.clear(0,0,0,0)
  if resolutionHandler._shader then lg.setShader(resolutionHandler._shader) end
  lg.origin()
end

function resolutionHandler.endRender()
  lg.setShader()
  lg.setCanvas()
  lg.pop()

  lg.push()
  if resolutionHandler._presentShader then lg.setShader(resolutionHandler._presentShader) end
  lg.translate(resolutionHandler._offsetX, resolutionHandler._offsetY)
  lg.scale(resolutionHandler._scaleX, resolutionHandler._scaleY)
  lg.draw(resolutionHandler._canvas, 0, 0)

  if resolutionHandler.config.letterbox then
    local winW, winH = resolutionHandler._winW, resolutionHandler._winH
    local cx = resolutionHandler._offsetX
    local cy = resolutionHandler._offsetY
    local sw = resolutionHandler.config.width * resolutionHandler._scaleX
    local sh = resolutionHandler.config.height * resolutionHandler._scaleY
    lg.origin()
    if cx > 0 then lg.rectangle('fill', 0, 0, cx, winH) end
    if winW - (cx + sw) > 0 then lg.rectangle('fill', cx + sw, 0, winW - (cx + sw), winH) end
    if cy > 0 then lg.rectangle('fill', 0, 0, winW, cy) end
    if winH - (cy + sh) > 0 then lg.rectangle('fill', 0, cy + sh, winW, winH - (cy + sh)) end
  end

  if resolutionHandler._presentShader then lg.setShader() end
  lg.pop()
end

function resolutionHandler.toGameCoords(screenX, screenY)
  local x = (screenX - resolutionHandler._offsetX) / resolutionHandler._scaleX
  local y = (screenY - resolutionHandler._offsetY) / resolutionHandler._scaleY
  return x, y
end
function resolutionHandler.toScreenCoords(gameX, gameY)
  local x = gameX * resolutionHandler._scaleX + resolutionHandler._offsetX
  local y = gameY * resolutionHandler._scaleY + resolutionHandler._offsetY
  return x, y
end

function resolutionHandler.getScale() return resolutionHandler._scaleX, resolutionHandler._scaleY end
function resolutionHandler.getOffset() return resolutionHandler._offsetX, resolutionHandler._offsetY end
function resolutionHandler.getVirtualSize() return resolutionHandler.config.width, resolutionHandler.config.height end
function resolutionHandler.getWindowSize() return resolutionHandler._winW, resolutionHandler._winH end
function resolutionHandler.getCanvas() return resolutionHandler._canvas end
function resolutionHandler.isFullscreen() return resolutionHandler.config.fullscreen end

function resolutionHandler.makeScanlineShader(strength)
  strength = strength or 0.02
  local code = [[
    extern number strength;
    vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc){
      vec4 c = Texel(tex, tc);
      float scan = sin(sc.y * 1.57) * strength;
      c.rgb -= scan;
      return c * color;
    }
  ]]
  local ok, sh = pcall(lg.newShader, code)
  if ok then
    pcall(sh.send, sh, 'strength', strength)
    return sh
  end
  return nil
end

return resolutionHandler