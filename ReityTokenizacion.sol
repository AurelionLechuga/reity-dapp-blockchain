// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title ReityTokenizacion
 * @notice Smart Contract de tokenizacion inmobiliaria fraccionada (Caso Reity SpA)
 */
contract ReityTokenizacion {
    // 1. PARTICIPANTES
    address public administradorReity;
    address public oraculoAutorizado;
    mapping(address => bool) public kycAprobado;
    address[] public listaInversionistas;

    // 2. ESTADO (Datos actuales del activo inmobiliario)
    string public nombreActivo = "Depto. Renta Providencia - Serie RTY-01";
    uint256 public totalTokens = 1000;
    uint256 public tokensDisponibles = 1000;
    uint256 public valorUF_CLP = 38500;
    bool public acuerdoIniciado = false;

    mapping(address => uint256) public balanceTokens;
    mapping(address => uint256) public dividendosPendientes;

    // Estado de consulta interna tipo DAO (no vinculante legalmente)
    uint256 public votosAprobarVenta;
    uint256 public votosRechazarVenta;
    mapping(address => bool) public yaVoto;

    // 3. TERMINOS Y CONDICIONES (Reglas del acuerdo)
    uint256 public constant PRECIO_TOKEN_WEI = 0.00001 ether;
    uint256 public constant COMISION_SECUNDARIA_BPS = 595; // 0.595% (595 / 100000)

    // Eventos auditables (CMF / SII)
    event AcuerdoIniciado(address indexed admin, uint256 timestamp);
    event TokensComprados(address indexed inversionista, uint256 cantidad, uint256 montoWei);
    event OraculoActualizado(uint256 nuevaUF, uint256 arriendoDistribuidoWei);
    event DividendosReclamados(address indexed inversionista, uint256 montoWei);
    event VentaSecundaria(address indexed vendedor, address indexed comprador, uint256 cantidad, uint256 comisionReity);
    event VotoDAORegistrado(address indexed votante, bool aprueba, uint256 pesoTokens);

    modifier soloAdmin() {
        require(msg.sender == administradorReity, "Solo el administrador de Reity puede ejecutar esto");
        _;
    }

    modifier contratoActivo() {
        require(acuerdoIniciado, "El acuerdo aun no ha sido firmado/iniciado por el administrador");
        _;
    }

    constructor() {
        administradorReity = msg.sender;
        oraculoAutorizado = msg.sender;
        kycAprobado[msg.sender] = true;
    }

    // 4. FUNCIONES Y FIRMA DIGITAL DE INICIO
    function iniciarEmision() external soloAdmin {
        require(!acuerdoIniciado, "El acuerdo ya fue iniciado");
        acuerdoIniciado = true;
        emit AcuerdoIniciado(msg.sender, block.timestamp);
    }

    function aprobarKYC(address _inversionista) external soloAdmin {
        kycAprobado[_inversionista] = true;
    }

    function comprarTokens(uint256 _cantidad) external payable contratoActivo {
        require(_cantidad > 0 && _cantidad <= tokensDisponibles, "Cantidad invalida o sin stock");
        require(msg.value == _cantidad * PRECIO_TOKEN_WEI, "Monto ETH exacto requerido");

        if (!kycAprobado[msg.sender]) {
            kycAprobado[msg.sender] = true;
        }
        if (balanceTokens[msg.sender] == 0) {
            listaInversionistas.push(msg.sender);
        }

        tokensDisponibles -= _cantidad;
        balanceTokens[msg.sender] += _cantidad;

        emit TokensComprados(msg.sender, _cantidad, msg.value);
    }

    // ORACULO: Ingresa valor oficial de la UF y distribuye arriendo mensual recaudado
    function actualizarOraculo(uint256 _nuevoValorUF) external payable contratoActivo {
        require(msg.sender == oraculoAutorizado || msg.sender == administradorReity, "No autorizado como oraculo");
        valorUF_CLP = _nuevoValorUF;

        uint256 tokensVendidos = totalTokens - tokensDisponibles;
        if (msg.value > 0 && tokensVendidos > 0) {
            for (uint256 i = 0; i < listaInversionistas.length; i++) {
                address inv = listaInversionistas[i];
                uint256 tenencia = balanceTokens[inv];
                if (tenencia > 0) {
                    uint256 dividendo = (msg.value * tenencia) / tokensVendidos;
                    dividendosPendientes[inv] += dividendo;
                }
            }
        }

        emit OraculoActualizado(_nuevoValorUF, msg.value);
    }

    function reclamarDividendos() external contratoActivo {
        uint256 monto = dividendosPendientes[msg.sender];
        require(monto > 0, "No tienes dividendos pendientes");

        dividendosPendientes[msg.sender] = 0;
        (bool enviado, ) = payable(msg.sender).call{value: monto}("");
        require(enviado, "Error al transferir dividendos");

        emit DividendosReclamados(msg.sender, monto);
    }

    // MERCADO SECUNDARIO (SAT) con comision oficial Reity de 0.595%
    function comprarEnMercadoSecundario(address _vendedor, uint256 _cantidad) external payable contratoActivo {
        require(_vendedor != msg.sender, "No puedes comprarte a ti mismo");
        require(_cantidad > 0 && balanceTokens[_vendedor] >= _cantidad, "El vendedor no tiene tokens suficientes");
        require(msg.value == _cantidad * PRECIO_TOKEN_WEI, "Monto ETH incorrecto");

        if (balanceTokens[msg.sender] == 0) {
            listaInversionistas.push(msg.sender);
        }

        uint256 comision = (msg.value * COMISION_SECUNDARIA_BPS) / 100000;
        uint256 pagoVendedor = msg.value - comision;

        balanceTokens[_vendedor] -= _cantidad;
        balanceTokens[msg.sender] += _cantidad;

        (bool okVendedor, ) = payable(_vendedor).call{value: pagoVendedor}("");
        require(okVendedor, "Fallo pago al vendedor");

        (bool okReity, ) = payable(administradorReity).call{value: comision}("");
        require(okReity, "Fallo pago de comision");

        emit VentaSecundaria(_vendedor, msg.sender, _cantidad, comision);
    }

    // GOBERNANZA TIPO DAO (Consulta ponderada por tenencia de tokens)
    function votarConsultaDAO(bool _aprobarVenta) external contratoActivo {
        uint256 peso = balanceTokens[msg.sender];
        require(peso > 0, "Debes poseer tokens para votar");
        require(!yaVoto[msg.sender], "Ya emitiste tu voto en esta consulta");

        yaVoto[msg.sender] = true;
        if (_aprobarVenta) {
            votosAprobarVenta += peso;
        } else {
            votosRechazarVenta += peso;
        }

        emit VotoDAORegistrado(msg.sender, _aprobarVenta, peso);
    }

    // LECTURA DE ESTADO CONSOLIDADO PARA EL FRONTEND
    function obtenerEstadoGeneral() external view returns (
        string memory,
        bool,
        uint256,
        uint256,
        uint256,
        uint256,
        uint256
    ) {
        return (
            nombreActivo,
            acuerdoIniciado,
            totalTokens,
            tokensDisponibles,
            valorUF_CLP,
            votosAprobarVenta,
            votosRechazarVenta
        );
    }
}
