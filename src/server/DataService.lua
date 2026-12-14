--[[
	DataService (ModuleScript) — fica em ServerScriptService
	Carrega e salva o progresso de cada jogador no DataStore.
	- Tenta de novo quando o Roblox falha
	- Se o carregamento falhar, NÃO salva por cima (protege o progresso antigo)
	- Salva sozinho a cada 2 minutos, ao sair e quando o servidor fecha
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local DataService = {}

local NOME_STORE = "FazendaDados_v1"
local TENTATIVAS = 3
local INTERVALO_AUTOSAVE = 120

local store
do
	local ok, erro = pcall(function()
		store = DataStoreService:GetDataStore(NOME_STORE)
	end)
	if not ok then
		warn("[DataService] DataStore indisponível: " .. tostring(erro))
	end
end

local sessoes = {} -- [player] = { dados = {...}, podeSalvar = bool }

local function copiar(tabela)
	local nova = {}
	for chave, valor in pairs(tabela) do
		nova[chave] = type(valor) == "table" and copiar(valor) or valor
	end
	return nova
end

local function dadosPadrao()
	return {
		versao = 1,
		moedas = Config.MOEDAS_INICIAIS,
		xp = 0,
		sementes = copiar(Config.SEMENTES_INICIAIS),
		colheita = {},
		canteiros = {},
		terrenosComprados = 0,
	}
end

-- Completa campos que não existiam em saves antigos
local function completar(dados)
	for chave, valor in pairs(dadosPadrao()) do
		if dados[chave] == nil then
			dados[chave] = valor
		end
	end
	return dados
end

local function chaveDe(player)
	return "jogador_" .. player.UserId
end

local function comTentativas(funcao)
	local ok, resultado
	for tentativa = 1, TENTATIVAS do
		ok, resultado = pcall(funcao)
		if ok then
			return true, resultado
		end
		if tentativa < TENTATIVAS then
			task.wait(1.5 * tentativa)
		end
	end
	return false, resultado
end

-- Devolve (dados, podeSalvar). Devolve nil se o jogador saiu durante o carregamento.
function DataService.Carregar(player)
	local dados
	local podeSalvar = store ~= nil

	if store then
		local ok, resultado = comTentativas(function()
			return store:GetAsync(chaveDe(player))
		end)
		if ok then
			dados = resultado
		else
			podeSalvar = false
			warn("[DataService] Falha ao carregar " .. player.Name .. ": " .. tostring(resultado))
		end
	end

	if type(dados) ~= "table" then
		dados = dadosPadrao()
	end
	completar(dados)

	if not player.Parent then
		return nil
	end

	sessoes[player] = { dados = dados, podeSalvar = podeSalvar }
	return dados, podeSalvar
end

function DataService.Obter(player)
	local sessao = sessoes[player]
	return sessao and sessao.dados
end

function DataService.Salvar(player)
	local sessao = sessoes[player]
	if not sessao or not sessao.podeSalvar or not store then
		return false
	end
	local ok, erro = comTentativas(function()
		store:UpdateAsync(chaveDe(player), function()
			return sessao.dados
		end)
	end)
	if not ok then
		warn("[DataService] Falha ao salvar " .. player.Name .. ": " .. tostring(erro))
	end
	return ok
end

function DataService.Liberar(player)
	DataService.Salvar(player)
	sessoes[player] = nil
end

-- Salvamento automático
task.spawn(function()
	while true do
		task.wait(INTERVALO_AUTOSAVE)
		for player in pairs(sessoes) do
			task.spawn(DataService.Salvar, player)
		end
	end
end)

-- Servidor fechando: salva todo mundo ao mesmo tempo
game:BindToClose(function()
	local pendentes = 0
	for player in pairs(sessoes) do
		pendentes += 1
		task.spawn(function()
			DataService.Salvar(player)
			pendentes -= 1
		end)
	end
	local inicio = os.clock()
	while pendentes > 0 and os.clock() - inicio < 25 do
		task.wait(0.1)
	end
end)

return DataService
