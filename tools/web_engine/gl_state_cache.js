// Answers the two WebGL state queries Emscripten makes every frame when it
// copies the offscreen picture to the canvas (blitOffscreenFramebuffer):
// gl.getParameter(SCISSOR_TEST) and gl.getParameter(DRAW_FRAMEBUFFER_BINDING).
// In Chrome those are synchronous round trips to the GPU process: the page
// stood still each frame until the GPU had drawn everything (~5 ms a frame).
// The state is tracked here as the game changes it, so nothing waits.
(function () {
  const P = WebGL2RenderingContext.prototype;
  const SCISSOR_TEST = 0x0C11, FRAMEBUFFER = 0x8D40, DRAW_FRAMEBUFFER = 0x8CA9, DRAW_FRAMEBUFFER_BINDING = 0x8CA6;
  const enable = P.enable, disable = P.disable, bindFramebuffer = P.bindFramebuffer, getParameter = P.getParameter;
  P.enable = function (cap) { if (cap === SCISSOR_TEST) this.__fogScissor = true; return enable.call(this, cap); };
  P.disable = function (cap) { if (cap === SCISSOR_TEST) this.__fogScissor = false; return disable.call(this, cap); };
  P.bindFramebuffer = function (target, fb) {
    if (target === FRAMEBUFFER || target === DRAW_FRAMEBUFFER) this.__fogDrawFb = fb;
    return bindFramebuffer.call(this, target, fb);
  };
  P.getParameter = function (pname) {
    if (pname === SCISSOR_TEST) return this.__fogScissor === true;
    if (pname === DRAW_FRAMEBUFFER_BINDING && this.__fogDrawFb !== undefined) return this.__fogDrawFb;
    return getParameter.call(this, pname);
  };
})();
