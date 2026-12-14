--[[
	Fazenda (Script) — fica em ServerScriptService
	Constrói o mapa (lotes, loja, barraca de venda) e controla toda a lógica da fazenda.
	Tudo que vale moeda é decidido AQUI no servidor (o cliente só pede).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local DataService = require(ServerScriptService:WaitForChild("DataService"))

------------------------------------------------------------------------
-- Remotes (comunicação cliente <-> servidor)
------------------------------------------------------------------------
local pastaRemotes = Instance.new("Folder")
pastaRemotes.Name = "Remotes"

local function novoRemote(nome)
	local remote = Instance.new("RemoteEvent")
	remote.Name = nome
	remote.Parent = pastaRemotes
	return remote
end

local RemoteAcao = novoRemote("Acao") -- cliente -> servidor (comprar, selecionar...)
local RemoteDados = novoRemote("Dados") -- servidor -> cliente (moedas, inventário...)
local RemoteAviso = novoRemote("Aviso") -- servidor -> cliente (mensagens na tela)
local RemoteAbrirLoja = novoRemote("AbrirLoja")
pastaRemotes.Parent = ReplicatedStorage

------------------------------------------------------------------------
-- Visual
------------------------------------------------------------------------
local CORES = {
	grama = Color3.fromRGB(106, 176, 76),
	bloqueado = Color3.fromRGB(70, 105, 55),
	arado = Color3.fromRGB(133, 94, 66),
	molhado = Color3.fromRGB(78, 52, 36),
	borda = Color3.fromRGB(120, 85, 55),
	caule = Color3.fromRGB(76, 153, 60),
	folha = Color3.fromRGB(96, 186, 70),
	cova = Color3.fromRGB(100, 70, 45),
	madeira = Color3.fromRGB(150, 105, 65),
	telhadoLoja = Color3.fromRGB(200, 60, 60),
	telhadoVenda = Color3.fromRGB(60, 130, 200),
}

local function novaParte(propriedades, pai)
	local parte = Instance.new("Part")
	parte.Anchored = true
	parte.TopSurface = Enum.SurfaceType.Smooth
	parte.BottomSurface = Enum.SurfaceType.Smooth
	for chave, valor in pairs(propriedades) do
		parte[chave] = valor
	end
	parte.Parent = pai
	return parte
end

local function novoLetreiro(pai, texto, altura, tamanho)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Letreiro"
	billboard.Size = tamanho or UDim2.fromOffset(220, 50)
	billboard.StudsOffset = Vector3.new(0, altura, 0)
	billboard.MaxDistance = 120
	local rotulo = Instance.new("TextLabel")
	rotulo.Name = "Texto"
	rotulo.Size = UDim2.fromScale(1, 1)
	rotulo.BackgroundTransparency = 1
	rotulo.Font = Enum.Font.FredokaOne
	rotulo.TextScaled = true
	rotulo.TextColor3 = Color3.new(1, 1, 1)
	rotulo.TextStrokeTransparency = 0.3
	rotulo.Text = texto
	rotulo.Parent = billboard
	billboard.Parent = pai
	return rotulo
end

local function novoPrompt(pai, acao, objeto, distancia)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Prompt"
	prompt.ActionText = acao
	prompt.ObjectText = objeto or ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distancia or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pai
	return prompt
end

------------------------------------------------------------------------
-- Estado do servidor
------------------------------------------------------------------------
local sessoes = {} -- [player] = { lote = lote, selecionada = idCultura }
local lotes = {}

local function avisar(player, texto, tipo)
	RemoteAviso:FireClient(player, texto, tipo or "info")
end

local function pertoDe(player, parte, distancia)
	local personagem = player.Character
	local raiz = personagem and personagem:FindFirstChild("HumanoidRootPart")
	return raiz ~= nil and (raiz.Position - parte.Position).Magnitude <= distancia
end

local function primeiraSemente(dados)
	for _, cultura in ipairs(Config.CULTURAS) do
		if (dados.sementes[cultura.id] or 0) > 0 then
			return cultura.id
		end
	end
	return nil
end

local function enviarDados(player)
	local dados = DataService.Obter(player)
	local sessao = sessoes[player]
	if not dados or not sessao then
		return
	end
	local nivel, xpNivel, xpNecessario = Config.CalcularNivel(dados.xp)
	RemoteDados:FireClient(player, {
		moedas = dados.moedas,
		nivel = nivel,
		xpNivel = xpNivel,
		xpNecessario = xpNecessario,
		sementes = dados.sementes,
		colheita = dados.colheita,
		selecionada = sessao.selecionada,
		lote = sessao.lote and sessao.lote.numero,
	})
end

------------------------------------------------------------------------
-- Canteiros (dados)
------------------------------------------------------------------------
local function estadoInicial(x, y)
	local area = Config.AREA_INICIAL
	if x >= area.min and x <= area.max and y >= area.min and y <= area.max then
		return "grama"
	end
	return "bloqueado"
end

local function obterCanteiro(dados, x, y)
	local chave = x .. "_" .. y
	local canteiro = dados.canteiros[chave]
	if not canteiro then
		canteiro = { estado = estadoInicial(x, y) }
		dados.canteiros[chave] = canteiro
	end
	-- Cultura que não existe mais no Config: volta para terra arada
	if canteiro.estado == "plantado" and not Config.CULTURA_POR_ID[canteiro.cultura] then
		canteiro.estado = "arado"
		canteiro.cultura = nil
		canteiro.regadoEm = nil
	end
	return canteiro
end

-- 0..1 (o tempo só conta depois de regar, e continua contando com o jogador offline)
local function progresso(canteiro, agora)
	if canteiro.estado ~= "plantado" or not canteiro.regadoEm then
		return 0
	end
	local cultura = Config.CULTURA_POR_ID[canteiro.cultura]
	return math.clamp((agora - canteiro.regadoEm) / cultura.tempo, 0, 1)
end

-- 0 = semente na cova, 1..3 = crescendo, 4 = pronto
local function estagioDe(canteiro, agora)
	if not canteiro.regadoEm then
		return 0
	end
	local p = progresso(canteiro, agora)
	if p >= 1 then
		return 4
	end
	return 1 + math.floor(p * 3)
end

------------------------------------------------------------------------
-- Canteiros (visual)
------------------------------------------------------------------------
local ALTURAS = { 0.8, 1.6, 2.4, 2.6 }
local ESCALAS = { 0.5, 0.8, 1, 1.1 }

local function limparPlanta(solo)
	local planta = solo:FindFirstChild("Planta")
	if planta then
		planta:Destroy()
	end
	solo:SetAttribute("Visual", nil)
end

local function construirPlanta(solo, cultura, estagio)
	limparPlanta(solo)
	local modelo = Instance.new("Model")
	modelo.Name = "Planta"
	local topo = solo.Position + Vector3.new(0, solo.Size.Y / 2, 0)

	local function peca(nome, tamanho, cframe, cor, forma)
		local parte = Instance.new("Part")
		parte.Name = nome
		parte.Anchored = true
		parte.CanCollide = false
		parte.CanQuery = false
		parte.CanTouch = false
		parte.CastShadow = false
		parte.Material = Enum.Material.SmoothPlastic
		if forma then
			parte.Shape = forma
		end
		parte.Size = tamanho
		parte.CFrame = cframe
		parte.Color = cor
		parte.Parent = modelo
		return parte
	end

	if estagio == 0 then
		peca("Cova", Vector3.new(1.6, 0.3, 1.6), CFrame.new(topo + Vector3.new(0, 0.15, 0)), CORES.cova)
	else
		local altura = ALTURAS[estagio]
		local escala = ESCALAS[estagio]
		peca("Caule", Vector3.new(0.35, altura, 0.35), CFrame.new(topo + Vector3.new(0, altura / 2, 0)), CORES.caule)
		for i = 0, 2 do
			local cframe = CFrame.new(topo + Vector3.new(0, altura * 0.6, 0))
				* CFrame.Angles(0, math.rad(i * 120), math.rad(30))
				* CFrame.new(0.9 * escala, 0, 0)
			peca("Folha", Vector3.new(1.8 * escala, 0.15, 0.8 * escala), cframe, CORES.folha)
		end
		if estagio == 4 then
			peca("Fruto", Vector3.new(1.3, 1.3, 1.3), CFrame.new(topo + Vector3.new(0, altura + 0.5, 0)), cultura.cor, Enum.PartType.Ball)
		end
	end

	modelo.Parent = solo
	solo:SetAttribute("Visual", cultura.id .. estagio)
end

local function renderizarCanteiro(lote, x, y, agora)
	local solo = lote.canteiros[x .. "_" .. y]
	local prompt = solo.Prompt
	local info = solo.Info
	local dados = lote.dono and DataService.Obter(lote.dono)

	if not dados then
		-- Lote sem dono
		limparPlanta(solo)
		solo.Material = Enum.Material.Grass
		solo.Color = CORES.grama
		prompt.ActionText = ""
		prompt.ObjectText = ""
		info.Enabled = false
		return
	end

	local canteiro = obterCanteiro(dados, x, y)

	if canteiro.estado ~= "plantado" then
		limparPlanta(solo)
		info.Enabled = false
	end

	if canteiro.estado == "bloqueado" then
		solo.Material = Enum.Material.Grass
		solo.Color = CORES.bloqueado
		prompt.ActionText = "Comprar terreno"
		prompt.ObjectText = "🪙 " .. Config.PrecoTerreno(dados.terrenosComprados)
	elseif canteiro.estado == "grama" then
		solo.Material = Enum.Material.Grass
		solo.Color = CORES.grama
		prompt.ActionText = "Arar"
		prompt.ObjectText = "Grama"
	elseif canteiro.estado == "arado" then
		solo.Material = Enum.Material.Ground
		solo.Color = CORES.arado
		prompt.ActionText = "Plantar"
		prompt.ObjectText = "Terra arada"
	elseif canteiro.estado == "plantado" then
		local cultura = Config.CULTURA_POR_ID[canteiro.cultura]
		local estagio = estagioDe(canteiro, agora)
		solo.Material = Enum.Material.Ground
		solo.Color = canteiro.regadoEm and CORES.molhado or CORES.arado
		if solo:GetAttribute("Visual") ~= cultura.id .. estagio then
			construirPlanta(solo, cultura, estagio)
		end
		prompt.ObjectText = cultura.icone .. " " .. cultura.nome
		info.Enabled = true
		if not canteiro.regadoEm then
			prompt.ActionText = "Regar"
			info.Texto.Text = "💧 Precisa de água"
		elseif estagio == 4 then
			prompt.ActionText = "Colher"
			info.Texto.Text = "✅ Pronto!"
		else
			prompt.ActionText = "Ver tempo"
			info.Texto.Text = "⏳ " .. Config.FormatarTempo(cultura.tempo - (agora - canteiro.regadoEm))
		end
	end
end

local function renderizarLote(lote)
	local agora = os.time()
	for x = 1, Config.GRADE do
		for y = 1, Config.GRADE do
			renderizarCanteiro(lote, x, y, agora)
		end
	end
end

------------------------------------------------------------------------
-- Canteiros (ações do jogador)
------------------------------------------------------------------------
local function aoAcionarCanteiro(player, lote, x, y)
	if lote.dono ~= player then
		return
	end
	local dados = DataService.Obter(player)
	local sessao = sessoes[player]
	if not dados or not sessao then
		return
	end

	local agora = os.time()
	local canteiro = obterCanteiro(dados, x, y)

	if canteiro.estado == "bloqueado" then
		local preco = Config.PrecoTerreno(dados.terrenosComprados)
		if dados.moedas < preco then
			avisar(player, ("Você precisa de 🪙 %d para comprar este terreno."):format(preco), "erro")
			return
		end
		dados.moedas -= preco
		dados.terrenosComprados += 1
		canteiro.estado = "grama"
		avisar(player, "Terreno comprado! Agora é só arar. 🌱", "sucesso")
		renderizarLote(lote) -- o preço dos outros terrenos mudou
		enviarDados(player)
		return
	elseif canteiro.estado == "grama" then
		canteiro.estado = "arado"
	elseif canteiro.estado == "arado" then
		local id = sessao.selecionada
		if not id or (dados.sementes[id] or 0) <= 0 then
			id = primeiraSemente(dados)
		end
		if not id then
			avisar(player, "Você não tem sementes! Compre na Loja de Sementes. 🛒", "erro")
			return
		end
		dados.sementes[id] -= 1
		if dados.sementes[id] <= 0 then
			dados.sementes[id] = nil
		end
		canteiro.estado = "plantado"
		canteiro.cultura = id
		canteiro.regadoEm = nil
		sessao.selecionada = id
		if not dados.sementes[id] then
			sessao.selecionada = primeiraSemente(dados)
		end
	elseif canteiro.estado == "plantado" then
		local cultura = Config.CULTURA_POR_ID[canteiro.cultura]
		if not canteiro.regadoEm then
			canteiro.regadoEm = agora
		elseif progresso(canteiro, agora) >= 1 then
			local quantidade = math.random() < Config.CHANCE_COLHEITA_DUPLA and 2 or 1
			dados.colheita[cultura.id] = (dados.colheita[cultura.id] or 0) + quantidade
			if quantidade == 2 then
				avisar(player, ("Colheita dupla! +2 %s %s"):format(cultura.icone, cultura.nome), "sucesso")
			end

			local nivelAntes = Config.CalcularNivel(dados.xp)
			dados.xp += cultura.xp
			local nivelDepois = Config.CalcularNivel(dados.xp)
			if nivelDepois > nivelAntes then
				avisar(player, ("⭐ Você subiu para o nível %d!"):format(nivelDepois), "sucesso")
				for _, nova in ipairs(Config.CULTURAS) do
					if nova.nivel > nivelAntes and nova.nivel <= nivelDepois then
						avisar(player, ("Nova semente na loja: %s %s"):format(nova.icone, nova.nome), "sucesso")
					end
				end
			end

			canteiro.estado = "arado"
			canteiro.cultura = nil
			canteiro.regadoEm = nil
		else
			local falta = cultura.tempo - (agora - canteiro.regadoEm)
			avisar(player, ("%s %s fica pronta em %s"):format(cultura.icone, cultura.nome, Config.FormatarTempo(falta)))
			return
		end
	end

	renderizarCanteiro(lote, x, y, agora)
	enviarDados(player)
end

------------------------------------------------------------------------
-- Mapa: lotes
------------------------------------------------------------------------
local pastaFazendas = Instance.new("Folder")
pastaFazendas.Name = "Fazendas"
pastaFazendas.Parent = workspace

-- 6 lotes: 3 ao norte e 3 ao sul, com a loja e a venda no meio
local POSICOES_LOTES = {
	Vector3.new(-60, 0, -55),
	Vector3.new(0, 0, -55),
	Vector3.new(60, 0, -55),
	Vector3.new(-60, 0, 55),
	Vector3.new(0, 0, 55),
	Vector3.new(60, 0, 55),
}

local function criarLote(numero, centro)
	local N, T = Config.GRADE, Config.TAMANHO_CANTEIRO
	local largura = N * T
	local direcao = centro.Z < 0 and 1 or -1 -- lado do lote virado para o centro do mapa

	local modelo = Instance.new("Model")
	modelo.Name = "Lote_" .. numero

	novaParte({
		Name = "Borda",
		Size = Vector3.new(largura + 4, 0.4, largura + 4),
		Position = centro + Vector3.new(0, 0.2, 0),
		Color = CORES.borda,
		Material = Enum.Material.WoodPlanks,
	}, modelo)

	local lote = { numero = numero, modelo = modelo, canteiros = {}, dono = nil }

	for x = 1, N do
		for y = 1, N do
			local solo = novaParte({
				Name = ("Canteiro_%d_%d"):format(x, y),
				Size = Vector3.new(T - 0.5, 1, T - 0.5),
				Position = centro + Vector3.new((x - (N + 1) / 2) * T, 0.5, (y - (N + 1) / 2) * T),
				Material = Enum.Material.Grass,
				Color = CORES.grama,
			}, modelo)

			local prompt = novoPrompt(solo, "", "", 9)
			prompt.Triggered:Connect(function(player)
				aoAcionarCanteiro(player, lote, x, y)
			end)

			local info = Instance.new("BillboardGui")
			info.Name = "Info"
			info.Size = UDim2.fromOffset(130, 28)
			info.StudsOffset = Vector3.new(0, 4, 0)
			info.MaxDistance = 30
			info.Enabled = false
			local texto = Instance.new("TextLabel")
			texto.Name = "Texto"
			texto.Size = UDim2.fromScale(1, 1)
			texto.BackgroundColor3 = Color3.fromRGB(40, 30, 20)
			texto.BackgroundTransparency = 0.35
			texto.TextColor3 = Color3.new(1, 1, 1)
			texto.Font = Enum.Font.GothamBold
			texto.TextScaled = true
			local cantos = Instance.new("UICorner")
			cantos.CornerRadius = UDim.new(0, 8)
			cantos.Parent = texto
			texto.Parent = info
			info.Parent = solo

			lote.canteiros[x .. "_" .. y] = solo
		end
	end

	-- Placa com o nome do dono
	local placa = novaParte({
		Name = "Placa",
		Size = Vector3.new(0.6, 6, 0.6),
		Position = centro + Vector3.new(0, 3, direcao * (largura / 2 + 4)),
		Color = CORES.madeira,
		Material = Enum.Material.Wood,
	}, modelo)
	lote.letreiro = novoLetreiro(placa, "Fazenda livre", 4.5, UDim2.fromOffset(260, 50))

	lote.spawn = CFrame.lookAt(
		centro + Vector3.new(0, 4, direcao * (largura / 2 + 9)),
		centro + Vector3.new(0, 4, 0)
	)

	modelo.Parent = pastaFazendas
	return lote
end

for numero, centro in ipairs(POSICOES_LOTES) do
	lotes[numero] = criarLote(numero, centro)
end

------------------------------------------------------------------------
-- Mapa: loja de sementes e barraca de venda
------------------------------------------------------------------------
local function criarBarraca(nome, posicao, corTelhado, titulo)
	local modelo = Instance.new("Model")
	modelo.Name = nome
	local balcao = novaParte({
		Name = "Balcao",
		Size = Vector3.new(10, 4, 4),
		Position = posicao + Vector3.new(0, 2, 0),
		Color = CORES.madeira,
		Material = Enum.Material.WoodPlanks,
	}, modelo)
	for _, lado in ipairs({ -4.5, 4.5 }) do
		novaParte({
			Name = "Poste",
			Size = Vector3.new(0.6, 9, 0.6),
			Position = posicao + Vector3.new(lado, 4.5, 1.5),
			Color = CORES.madeira,
			Material = Enum.Material.Wood,
		}, modelo)
	end
	novaParte({
		Name = "Telhado",
		Size = Vector3.new(12, 0.6, 6),
		Position = posicao + Vector3.new(0, 9.3, 0.5),
		Color = corTelhado,
		Material = Enum.Material.Fabric,
	}, modelo)
	novoLetreiro(balcao, titulo, 9, UDim2.fromOffset(240, 50))
	modelo.Parent = workspace
	return balcao
end

local balcaoLoja = criarBarraca("LojaSementes", Vector3.new(-20, 0, 0), CORES.telhadoLoja, "🌱 Loja de Sementes")
local promptLoja = novoPrompt(balcaoLoja, "Abrir loja", "Loja de Sementes", 12)
promptLoja.Triggered:Connect(function(player)
	RemoteAbrirLoja:FireClient(player)
end)

local balcaoVenda = criarBarraca("BarracaVenda", Vector3.new(20, 0, 0), CORES.telhadoVenda, "🧺 Venda da Colheita")
local promptVenda = novoPrompt(balcaoVenda, "Vender tudo", "Venda da Colheita", 12)
promptVenda.Triggered:Connect(function(player)
	local dados = DataService.Obter(player)
	if not dados then
		return
	end
	local total, itens = 0, 0
	for id, quantidade in pairs(dados.colheita) do
		local cultura = Config.CULTURA_POR_ID[id]
		if cultura then
			total += cultura.precoVenda * quantidade
			itens += quantidade
		end
	end
	if itens == 0 then
		avisar(player, "Nada para vender ainda. Vá colher! 🧺", "erro")
		return
	end
	dados.colheita = {}
	dados.moedas += total
	avisar(player, ("Vendeu %d itens por 🪙 %d!"):format(itens, total), "sucesso")
	enviarDados(player)
end)

------------------------------------------------------------------------
-- Pedidos vindos do cliente
------------------------------------------------------------------------
RemoteAcao.OnServerEvent:Connect(function(player, tipo, arg1, arg2)
	local dados = DataService.Obter(player)
	local sessao = sessoes[player]
	if not dados or not sessao then
		return
	end

	if tipo == "Sincronizar" then
		enviarDados(player)
	elseif tipo == "Selecionar" then
		if type(arg1) == "string" and Config.CULTURA_POR_ID[arg1] then
			sessao.selecionada = arg1
			enviarDados(player)
		end
	elseif tipo == "Comprar" then
		local cultura = type(arg1) == "string" and Config.CULTURA_POR_ID[arg1]
		local quantidade = tonumber(arg2)
		if not cultura or not quantidade or quantidade ~= math.floor(quantidade) or quantidade < 1 or quantidade > 100 then
			return
		end
		if not pertoDe(player, balcaoLoja, Config.DISTANCIA_MAXIMA_LOJA) then
			avisar(player, "Chegue mais perto da loja.", "erro")
			return
		end
		if Config.CalcularNivel(dados.xp) < cultura.nivel then
			avisar(player, ("%s %s libera no nível %d."):format(cultura.icone, cultura.nome, cultura.nivel), "erro")
			return
		end
		local custo = cultura.precoSemente * quantidade
		if dados.moedas < custo then
			avisar(player, "Moedas insuficientes.", "erro")
			return
		end
		dados.moedas -= custo
		dados.sementes[cultura.id] = (dados.sementes[cultura.id] or 0) + quantidade
		if not sessao.selecionada or not dados.sementes[sessao.selecionada] then
			sessao.selecionada = cultura.id
		end
		avisar(player, ("Comprou %dx semente de %s %s"):format(quantidade, cultura.icone, cultura.nome), "sucesso")
		enviarDados(player)
	end
end)

------------------------------------------------------------------------
-- Crescimento: atualiza as plantas regadas a cada segundo
------------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(1)
		local agora = os.time()
		for _, lote in ipairs(lotes) do
			local dados = lote.dono and DataService.Obter(lote.dono)
			if dados then
				for chave, canteiro in pairs(dados.canteiros) do
					if canteiro.estado == "plantado" and canteiro.regadoEm then
						local x, y = string.match(chave, "^(%d+)_(%d+)$")
						if x then
							renderizarCanteiro(lote, tonumber(x), tonumber(y), agora)
						end
					end
				end
			end
		end
	end
end)

------------------------------------------------------------------------
-- Entrada e saída de jogadores
------------------------------------------------------------------------
local function levarParaFazenda(player)
	local sessao = sessoes[player]
	local personagem = player.Character
	if not sessao or not personagem then
		return
	end
	local raiz = personagem:WaitForChild("HumanoidRootPart", 5)
	if raiz and sessoes[player] == sessao then
		task.wait(0.2)
		personagem:PivotTo(sessao.lote.spawn)
	end
end

local function loteLivre()
	for _, lote in ipairs(lotes) do
		if not lote.dono then
			return lote
		end
	end
	return nil
end

local function aoEntrar(player)
	local dados, podeSalvar = DataService.Carregar(player)
	if not dados then
		return
	end

	local lote = loteLivre()
	if not lote then
		player:Kick("Este servidor está cheio. Entre em outro!")
		return
	end

	lote.dono = player
	lote.modelo:SetAttribute("DonoId", player.UserId)
	lote.letreiro.Text = "🌾 Fazenda de " .. player.DisplayName
	sessoes[player] = { lote = lote, selecionada = primeiraSemente(dados) }

	renderizarLote(lote)
	enviarDados(player)

	if not podeSalvar then
		avisar(player, "⚠️ Seu progresso NÃO será salvo nesta sessão (DataStore indisponível).", "erro")
	end

	player.CharacterAdded:Connect(function()
		levarParaFazenda(player)
	end)
	if player.Character then
		task.spawn(levarParaFazenda, player)
	end
end

local function aoSair(player)
	local sessao = sessoes[player]
	if sessao then
		local lote = sessao.lote
		sessoes[player] = nil
		lote.dono = nil
		lote.modelo:SetAttribute("DonoId", nil)
		lote.letreiro.Text = "Fazenda livre"
		renderizarLote(lote)
	end
	DataService.Liberar(player)
end

Players.PlayerAdded:Connect(aoEntrar)
Players.PlayerRemoving:Connect(aoSair)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(aoEntrar, player)
end
