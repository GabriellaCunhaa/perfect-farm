--[[
	Interface (LocalScript) — fica em StarterPlayer > StarterPlayerScripts
	Desenha toda a interface: moedas, nível, celeiro, barra de sementes, loja e avisos.
	Não decide nada de valor: só mostra os dados e manda pedidos ao servidor.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RemoteAcao = Remotes:WaitForChild("Acao")
local RemoteDados = Remotes:WaitForChild("Dados")
local RemoteAviso = Remotes:WaitForChild("Aviso")
local RemoteAbrirLoja = Remotes:WaitForChild("AbrirLoja")

local jogador = Players.LocalPlayer
local playerGui = jogador:WaitForChild("PlayerGui")

-- Sem ferramentas por enquanto: as teclas 1-9 ficam para as sementes
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local estado = nil -- últimos dados recebidos do servidor

local COR = {
	fundo = Color3.fromRGB(255, 248, 230),
	madeira = Color3.fromRGB(139, 94, 60),
	madeiraEscura = Color3.fromRGB(96, 62, 38),
	verde = Color3.fromRGB(96, 170, 72),
	texto = Color3.fromRGB(70, 45, 25),
	ouro = Color3.fromRGB(255, 196, 0),
	vermelho = Color3.fromRGB(214, 76, 64),
	cinza = Color3.fromRGB(175, 165, 155),
	branco = Color3.new(1, 1, 1),
}

------------------------------------------------------------------------
-- Ajudantes
------------------------------------------------------------------------
local function criar(classe, propriedades, filhos)
	local objeto = Instance.new(classe)
	for chave, valor in pairs(propriedades or {}) do
		if chave ~= "Parent" then
			objeto[chave] = valor
		end
	end
	for _, filho in ipairs(filhos or {}) do
		filho.Parent = objeto
	end
	if propriedades and propriedades.Parent then
		objeto.Parent = propriedades.Parent
	end
	return objeto
end

local function canto(raio)
	return criar("UICorner", { CornerRadius = UDim.new(0, raio or 10) })
end

local function contorno(cor, espessura)
	return criar("UIStroke", {
		Color = cor,
		Thickness = espessura or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function rotulo(propriedades)
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		TextColor3 = COR.texto,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for chave, valor in pairs(propriedades) do
		base[chave] = valor
	end
	return criar("TextLabel", base)
end

local function botao(propriedades)
	local base = {
		AutoButtonColor = true,
		Font = Enum.Font.FredokaOne,
		TextColor3 = COR.branco,
		TextSize = 16,
		BackgroundColor3 = COR.verde,
	}
	for chave, valor in pairs(propriedades) do
		base[chave] = valor
	end
	return criar("TextButton", base, { canto(8) })
end

------------------------------------------------------------------------
-- Tela
------------------------------------------------------------------------
local gui = criar("ScreenGui", {
	Name = "FazendaUI",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

-- Painel de status (canto superior esquerdo)
local painel = criar("Frame", {
	Name = "Status",
	Size = UDim2.fromOffset(230, 92),
	Position = UDim2.fromOffset(12, 12),
	BackgroundColor3 = COR.fundo,
	Parent = gui,
}, { canto(12), contorno(COR.madeira, 3) })

local rotuloMoedas = rotulo({
	Size = UDim2.new(1, -20, 0, 30),
	Position = UDim2.fromOffset(10, 6),
	TextSize = 26,
	Text = "🪙 0",
	Parent = painel,
})

local rotuloNivel = rotulo({
	Size = UDim2.new(1, -20, 0, 22),
	Position = UDim2.fromOffset(10, 38),
	TextSize = 18,
	Text = "⭐ Nível 1",
	Parent = painel,
})

local barraFundo = criar("Frame", {
	Size = UDim2.new(1, -20, 0, 16),
	Position = UDim2.fromOffset(10, 66),
	BackgroundColor3 = COR.madeiraEscura,
	Parent = painel,
}, { canto(8) })

local barraXP = criar("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = COR.ouro,
	Parent = barraFundo,
}, { canto(8) })

local textoXP = rotulo({
	Size = UDim2.fromScale(1, 1),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = COR.branco,
	TextSize = 12,
	Font = Enum.Font.GothamBold,
	ZIndex = 2,
	Text = "0 / 20 XP",
	Parent = barraFundo,
})

-- Celeiro (o que foi colhido e ainda não foi vendido)
local celeiro = criar("Frame", {
	Name = "Celeiro",
	Size = UDim2.fromOffset(230, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.fromOffset(12, 112),
	BackgroundColor3 = COR.fundo,
	Parent = gui,
}, {
	canto(12),
	contorno(COR.madeira, 3),
	criar("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}),
})

local textoCeleiro = rotulo({
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	TextWrapped = true,
	TextSize = 16,
	Text = "🧺 Celeiro vazio",
	Parent = celeiro,
})

-- Barra de sementes (parte de baixo)
local barraSementes = criar("Frame", {
	Name = "Sementes",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(0, 76),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundColor3 = COR.fundo,
	Parent = gui,
}, {
	canto(12),
	contorno(COR.madeira, 3),
	criar("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}),
	criar("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
})

------------------------------------------------------------------------
-- Avisos (topo da tela)
------------------------------------------------------------------------
local areaAvisos = criar("Frame", {
	Name = "Avisos",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 12),
	Size = UDim2.fromOffset(420, 300),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	criar("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}),
})

local contadorAvisos = 0
local CORES_AVISO = {
	info = COR.madeira,
	sucesso = COR.verde,
	erro = COR.vermelho,
}

local function mostrarAviso(texto, tipo)
	contadorAvisos += 1
	local caixa = rotulo({
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.05,
		BackgroundColor3 = CORES_AVISO[tipo] or COR.madeira,
		TextColor3 = COR.branco,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 18,
		Text = texto,
		LayoutOrder = contadorAvisos,
		Parent = areaAvisos,
	})
	canto(10).Parent = caixa
	criar("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }).Parent = caixa

	-- No máximo 4 avisos ao mesmo tempo
	local avisos = {}
	for _, filho in ipairs(areaAvisos:GetChildren()) do
		if filho:IsA("TextLabel") then
			table.insert(avisos, filho)
		end
	end
	table.sort(avisos, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #avisos - 4 do
		avisos[i]:Destroy()
	end

	task.delay(3, function()
		if caixa.Parent then
			local sumir = TweenInfo.new(0.4)
			TweenService:Create(caixa, sumir, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.4)
			caixa:Destroy()
		end
	end)
end

------------------------------------------------------------------------
-- Loja de sementes
------------------------------------------------------------------------
local loja = criar("Frame", {
	Name = "Loja",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.75),
	BackgroundColor3 = COR.fundo,
	Visible = false,
	ZIndex = 5,
	Parent = gui,
}, {
	canto(16),
	contorno(COR.madeira, 4),
	criar("UISizeConstraint", { MaxSize = Vector2.new(480, 440) }),
})

local tituloLoja = criar("Frame", {
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = COR.madeira,
	ZIndex = 5,
	Parent = loja,
}, { canto(16) })

rotulo({
	Size = UDim2.new(1, -70, 1, 0),
	Position = UDim2.fromOffset(16, 0),
	TextColor3 = COR.branco,
	TextSize = 24,
	ZIndex = 6,
	Text = "🌱 Loja de Sementes",
	Parent = tituloLoja,
})

local botaoFechar = botao({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(36, 36),
	BackgroundColor3 = COR.vermelho,
	Text = "X",
	TextSize = 20,
	ZIndex = 6,
	Parent = tituloLoja,
})
botaoFechar.MouseButton1Click:Connect(function()
	loja.Visible = false
end)

local listaLoja = criar("ScrollingFrame", {
	Position = UDim2.fromOffset(10, 58),
	Size = UDim2.new(1, -20, 1, -68),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = COR.madeira,
	ZIndex = 5,
	Parent = loja,
}, {
	criar("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
	criar("UIPadding", { PaddingRight = UDim.new(0, 8) }),
})

local linhasLoja = {} -- [id] = { botoes = {...}, cadeado = TextLabel }

local function comprar(id, quantidade)
	RemoteAcao:FireServer("Comprar", id, quantidade)
end

for _, cultura in ipairs(Config.CULTURAS) do
	local linha = criar("Frame", {
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundColor3 = COR.branco,
		LayoutOrder = cultura.ordem,
		ZIndex = 5,
		Parent = listaLoja,
	}, { canto(10), contorno(COR.cinza, 1) })

	rotulo({
		Size = UDim2.fromOffset(52, 64),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 34,
		ZIndex = 6,
		Text = cultura.icone,
		Parent = linha,
	})
	rotulo({
		Position = UDim2.fromOffset(54, 8),
		Size = UDim2.new(1, -220, 0, 24),
		TextSize = 20,
		ZIndex = 6,
		Text = cultura.nome,
		Parent = linha,
	})
	rotulo({
		Position = UDim2.fromOffset(54, 34),
		Size = UDim2.new(1, -220, 0, 20),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextScaled = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 6,
		Text = ("Vende 🪙%d · ⏱ %s · +%d XP"):format(cultura.precoVenda, Config.FormatarTempo(cultura.tempo), cultura.xp),
		Parent = linha,
	})

	local botoes = {}
	for indice, quantidade in ipairs({ 1, 5 }) do
		local b = botao({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8 - (2 - indice) * 80, 0.5, 0),
			Size = UDim2.fromOffset(74, 44),
			TextSize = 14,
			ZIndex = 6,
			Text = ("%dx\n🪙 %d"):format(quantidade, cultura.precoSemente * quantidade),
			Parent = linha,
		})
		b:SetAttribute("Custo", cultura.precoSemente * quantidade)
		b.MouseButton1Click:Connect(function()
			comprar(cultura.id, quantidade)
		end)
		table.insert(botoes, b)
	end

	local cadeado = rotulo({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(150, 44),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = COR.cinza,
		TextSize = 18,
		ZIndex = 6,
		Text = ("🔒 Nível %d"):format(cultura.nivel),
		Visible = false,
		Parent = linha,
	})

	linhasLoja[cultura.id] = { botoes = botoes, cadeado = cadeado }
end

local function atualizarLoja()
	if not estado then
		return
	end
	for _, cultura in ipairs(Config.CULTURAS) do
		local linha = linhasLoja[cultura.id]
		local liberada = estado.nivel >= cultura.nivel
		linha.cadeado.Visible = not liberada
		for _, b in ipairs(linha.botoes) do
			b.Visible = liberada
			b.BackgroundColor3 = estado.moedas >= b:GetAttribute("Custo") and COR.verde or COR.cinza
		end
	end
end

RemoteAbrirLoja.OnClientEvent:Connect(function()
	atualizarLoja()
	loja.Visible = true
end)

-- Fecha a loja se o jogador se afastar
task.spawn(function()
	while true do
		task.wait(0.5)
		if loja.Visible then
			local balcao = workspace:FindFirstChild("LojaSementes") and workspace.LojaSementes:FindFirstChild("Balcao")
			local personagem = jogador.Character
			local raiz = personagem and personagem:FindFirstChild("HumanoidRootPart")
			if balcao and raiz and (raiz.Position - balcao.Position).Magnitude > Config.DISTANCIA_MAXIMA_LOJA + 5 then
				loja.Visible = false
			end
		end
	end
end)

------------------------------------------------------------------------
-- Atualizações a partir dos dados
------------------------------------------------------------------------
local sementesVisiveis = {} -- ids na ordem da barra (para as teclas 1-9)

local function atualizarStatus()
	rotuloMoedas.Text = "🪙 " .. estado.moedas
	rotuloNivel.Text = "⭐ Nível " .. estado.nivel
	textoXP.Text = ("%d / %d XP"):format(estado.xpNivel, estado.xpNecessario)
	TweenService:Create(barraXP, TweenInfo.new(0.3), {
		Size = UDim2.fromScale(math.clamp(estado.xpNivel / estado.xpNecessario, 0, 1), 1),
	}):Play()
end

local function atualizarCeleiro()
	local partes = {}
	for _, cultura in ipairs(Config.CULTURAS) do
		local quantidade = estado.colheita[cultura.id]
		if quantidade and quantidade > 0 then
			table.insert(partes, cultura.icone .. " " .. quantidade)
		end
	end
	if #partes == 0 then
		textoCeleiro.Text = "🧺 Celeiro vazio"
	else
		textoCeleiro.Text = "🧺 " .. table.concat(partes, "   ")
	end
end

local function atualizarBarraSementes()
	for _, filho in ipairs(barraSementes:GetChildren()) do
		if filho:IsA("GuiObject") then
			filho:Destroy()
		end
	end
	table.clear(sementesVisiveis)

	for _, cultura in ipairs(Config.CULTURAS) do
		local quantidade = estado.sementes[cultura.id]
		if quantidade and quantidade > 0 then
			table.insert(sementesVisiveis, cultura.id)
			local tecla = #sementesVisiveis
			local selecionada = estado.selecionada == cultura.id
			local slot = criar("TextButton", {
				Size = UDim2.fromOffset(60, 60),
				BackgroundColor3 = selecionada and COR.ouro or COR.branco,
				AutoButtonColor = true,
				Text = "",
				LayoutOrder = cultura.ordem,
				Parent = barraSementes,
			}, { canto(10), contorno(selecionada and COR.madeiraEscura or COR.cinza, selecionada and 3 or 1) })
			rotulo({ Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 30, Text = cultura.icone, Parent = slot })
			rotulo({
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -4, 1, -2),
				Size = UDim2.fromOffset(40, 16),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextSize = 14,
				Text = "x" .. quantidade,
				Parent = slot,
			})
			if tecla <= 9 then
				rotulo({
					Position = UDim2.fromOffset(5, 2),
					Size = UDim2.fromOffset(16, 16),
					TextSize = 12,
					TextColor3 = COR.cinza,
					Text = tostring(tecla),
					Parent = slot,
				})
			end
			slot.MouseButton1Click:Connect(function()
				RemoteAcao:FireServer("Selecionar", cultura.id)
			end)
		end
	end

	if #sementesVisiveis == 0 then
		rotulo({
			Size = UDim2.fromOffset(300, 60),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 18,
			Text = "Sem sementes. Visite a loja 🌱",
			Parent = barraSementes,
		})
	end
end

-- Só os canteiros da SUA fazenda mostram o botão de ação
local function ajustarPrompt(prompt)
	local lote = prompt.Parent
	while lote and lote.Parent and lote.Parent.Name ~= "Fazendas" do
		lote = lote.Parent
	end
	prompt.Enabled = lote ~= nil and estado ~= nil and lote.Name == "Lote_" .. tostring(estado.lote)
end

local function atualizarPrompts()
	local pasta = workspace:FindFirstChild("Fazendas")
	if not pasta then
		return
	end
	for _, objeto in ipairs(pasta:GetDescendants()) do
		if objeto:IsA("ProximityPrompt") then
			ajustarPrompt(objeto)
		end
	end
end

task.spawn(function()
	local pasta = workspace:WaitForChild("Fazendas")
	pasta.DescendantAdded:Connect(function(objeto)
		if objeto:IsA("ProximityPrompt") then
			ajustarPrompt(objeto)
		end
	end)
	atualizarPrompts()
end)

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local loteAnterior = nil

RemoteDados.OnClientEvent:Connect(function(dados)
	estado = dados
	atualizarStatus()
	atualizarCeleiro()
	atualizarBarraSementes()
	atualizarLoja()
	if dados.lote ~= loteAnterior then
		loteAnterior = dados.lote
		atualizarPrompts()
	end
end)

RemoteAviso.OnClientEvent:Connect(mostrarAviso)

local TECLAS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

UserInputService.InputBegan:Connect(function(entrada, processado)
	if processado then
		return
	end
	local indice = TECLAS[entrada.KeyCode]
	if indice and sementesVisiveis[indice] then
		RemoteAcao:FireServer("Selecionar", sementesVisiveis[indice])
	end
end)

RemoteAcao:FireServer("Sincronizar")
