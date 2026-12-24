--information:PageRoll_S(シーンチェンジ) ${PACKAGE_VERSION} by ${AUTHOR}
---$script_tips:ページを丸めるように画像を変形してシーンチェンジします．
--label:シーンチェンジ
--require:${LEAST_AVIUTL_VERSION}
---$tips:時間制御で 0 から 100 まで緩急を付けた移動を設定できます．
---$track:進捗, min = 0, max = 100, step = 0.01
local progress = 0

---$checksection:反転
local reverse = false

---$tips:巻き取る角度を指定．0 で真上方向に，時計回りに正．
---$track:角度, min = -3600, max = 3600, step = 0.01, scale = 0.1
local angle = -90

---$track:太さ, min = 2, max = 150, step = 0.01, scale = 0.33334
local width = 20

--group:カメラ設定,false
---$track:視点X, min = -4000, max = 4000, step = 0.01, scale = 0.25
local X = 0

---$track:視点Y, min = -4000, max = 4000, step = 0.01, scale = 0.25
local Y = 0

--trackgroup@X,Y:camera_pos
---$track:視野角, min = 0, max = 120, step = 0.01
local fov = 70

--group
---$track:陰影, min = 0, max = 100, step = 0.01
local shadow = 50

--group:裏地設定,false
---$select:裏地
---上側 = 0
---下側 = 1
---指定画像 = 2
---仮想バッファ = 3
---一時キャッシュ = 4
---単色 = 5
local backface = 0

---$file:裏地画像
local file_image = ""

--hide@file_image:backface~=2
---$tips:"cache:---" の "---" 部分．「裏地」で「一時キャッシュ」指定時のみ有効．
---$string:キャッシュ名
local cache_name = "my_cache"

--hide@cache_name:backface~=4
---$color:裏地色
local back_color = 0xffffff

--hide@back_color:backface~=5
---$select:裏地向き
---通常 = 0
---左右反転 = 1
---上下反転 = 2
---180°反転 = 3
local back_orient = 0

--hide@back_orient:backface==5
---$checksection:表地でクリップ
local clip_back = false

--group:その他,false
---$nolang: name
---$tips:PI = {
---     :  progress: number?,
---     :  reverse: boolean|number|nil,
---     :  angle: number?,
---     :  width: number?,
---     :  X: number?,
---     :  Y: number?,
---     :  fov: number?,
---     :  shadow: number?,
---     :  backface: string?,
---     :  file_image: string?,
---     :  cache_name: string?,
---     :  back_color: number?,
---     :  back_orient: string?,
---     :  clip_back: boolean|number|nil,
---     :}
---$value:PI
local PI = {}

--[[pixelshader@combine:
---$include "transition_combine.hlsl"
]]
local obj, math, tonumber, type = obj, math, tonumber, type;

-- set anchors.
if obj.getoption("gui") then obj.setanchor("X,Y", 0, "line") end

--#region PI / normalize parameters.

-- take parameters.
local function as_bool(t, v)
	if type(t) == "boolean" then return t;
	elseif type(t) == "number" then return t ~= 0;
	else return v end
end
if type(PI.progress) == "number" then progress = PI.progress / 100;
elseif type(PI.phase) == "number" then progress = PI.phase; -- legacy compatibility.
elseif obj.getoption("track_mode", "progress") ~= 0 then progress = progress / 100;
else progress = obj.getvalue("scenechange") end
angle = tonumber(PI.angle) or angle;
width = tonumber(PI.width) or width;
X = tonumber(PI.X) or X;
Y = tonumber(PI.Y) or Y;
fov = tonumber(PI.fov) or fov;
shadow = tonumber(PI.shadow) or shadow;
if PI.backface then
	local name2num = {
		[0] = 0, 1, 2; -- legacy compatibility.
		["上側"] = 0, ["下側"] = 1, ["指定画像"] = 2, ["仮想バッファ"] = 3, ["一時キャッシュ"] = 4, ["単色"] = 5
	};
	backface = name2num[PI.backface] or backface;
end
file_image = type(PI.file_image) == "string" and PI.file_image or file_image;
cache_name = type(PI.cache_name) == "string" and PI.cache_name or cache_name;
back_color = tonumber(PI.back_color) or back_color;
local back_orient_name;
if type(PI.back_orient) == "string" then back_orient_name = PI.back_orient;
else
	-- legacy compatibility.
	back_orient_name = tonumber(PI.back_orient) or back_orient;
end
clip_back = as_bool(PI.clip_back, clip_back);
reverse = as_bool(PI.reverse, reverse);

-- normalize parameters.
angle = math.pi / 180 * angle;
width = math.max(width / 100 * (obj.screen_w ^ 2 + obj.screen_h ^ 2) ^ 0.5, 8);
fov = math.min(math.max(math.pi / 180 * fov, 0), (2 / 3) * math.pi);
shadow = math.min(math.max(shadow / 100, 0), 1);
backface = math.min(math.max(math.floor(0.5 + backface), 0), 5);
if #file_image < 4 then
	-- no valid file name.
	if backface == 2 then backface = 0 end
end
back_color = math.floor(0.5 + back_color) % 2 ^ 24;
if type(back_orient_name) ~= "string" then
	back_orient_name = ({
		[0] = "通常", "左右反転", "上下反転", "180°反転"
	})[back_orient_name] or "通常";
end
progress = math.min(math.max(progress, 0), 1);

--#endregion PI / normalize parameters.

-- further calculations.
if reverse then
	progress = 1 - progress;
	local cache_orig = "cache:pageroll_s/obj";
	assert(obj.copybuffer(cache_orig, "object"));
	assert(obj.copybuffer("object", "framebuffer"));
	assert(obj.copybuffer("framebuffer", cache_orig));
end
local c, s = math.cos(angle), math.sin(angle);
local distance = progress * (width / 2 + math.abs(s) * obj.screen_w + math.abs(c) * obj.screen_h);

-- apply rolling deformation.
obj.effect("PageRoll_S", "PI",
	("distance=%s,angle=%s,width=%s,X=%s,Y=%s,fov=%s,shadow=%s,unbound=false,backface=%q,cache_name=%q,back_color=0x%06x,back_orient=%q,clip_back=%s,file_image=%q"):format(
		distance, 180 / math.pi * angle, width, X, Y, 180 / math.pi * fov, 100 * shadow,
		backface == 0 and "元画像" or
		backface == 1 and "フレームバッファ" or
		backface == 2 and "元画像/画像ファイル" or
		backface == 3 and "仮想バッファ" or
		backface == 4 and "一時キャッシュ" or
		"単色", cache_name, back_color,
		back_orient_name, clip_back and "true" or "false", file_image));

-- shade and combine.
obj.pixelshader("combine", "framebuffer", { "object", "framebuffer" },
{
	2 * s / width, -2 * c / width;
	(s > 0 and 0 or obj.screen_w) + s * distance,
	(c > 0 and obj.screen_h or 0) - c * distance;
	shadow,
});
