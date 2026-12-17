-- Res Extensa key config: the ink ground under everything (r11)
return Def.ActorFrame {
	Def.Quad {
		InitCommand = function(self)
			self:FullScreen():diffuse(color("#0a0a0a"))
		end,
	},
}
