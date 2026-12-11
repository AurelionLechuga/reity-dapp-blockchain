// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract AcademicCertificates is Ownable, ReentrancyGuard {

    struct Certificado {
        uint256 idCertificado;
        string nombreGraduado;
        bytes32 hashContenido;
        bool activo;
    }

    mapping(address => Certificado) public certificados;

    event CertificadoEmitido(address indexed studentWallet, uint256 idCertificado, bytes32 hashContenido);
    event CertificadoInvalidado(address indexed studentWallet, uint256 idCertificado);

    constructor() Ownable(msg.sender) {}

    function emitirCertificado(
        address studentWallet,
        uint256 idCertificado,
        string memory nombreGraduado,
        bytes32 hashContenido
    ) external onlyOwner nonReentrant {
        // 1. TODO: Validar que la wallet no sea la dirección cero
        require(studentWallet != address(0), "La wallet del estudiante no puede ser la direccion cero");

        // 2. TODO: Evitar certificados duplicados por wallet
        require(certificados[studentWallet].idCertificado == 0, "Esta wallet ya posee un certificado registrado");

        // 3. TODO: Evitar hashes vacíos
        require(hashContenido != bytes32(0), "El hash del contenido no puede estar vacio");

        certificados[studentWallet] = Certificado({
            idCertificado: idCertificado,
            nombreGraduado: nombreGraduado,
            hashContenido: hashContenido,
            activo: true
        });

        emit CertificadoEmitido(studentWallet, idCertificado, hashContenido);
    }

    function invalidarCertificado(address studentWallet) external onlyOwner nonReentrant {
        // 4. TODO: Validar que el certificado exista y esté activo antes de revocar
        require(certificados[studentWallet].activo == true, "El certificado no existe o ya esta inactivo");

        certificados[studentWallet].activo = false;

        emit CertificadoInvalidado(studentWallet, certificados[studentWallet].idCertificado);
    }

    function verificarCertificado(address studentWallet)
        external
        view
        returns (
            uint256 idCertificado,
            string memory nombreGraduado,
            bytes32 hashContenido,
            bool activo
        )
    {
        // 5. TODO: Validar que exista un certificado activo para la wallet consultada
        require(certificados[studentWallet].activo == true, "No existe un certificado activo para esta wallet");

        Certificado memory cert = certificados[studentWallet];
        return (cert.idCertificado, cert.nombreGraduado, cert.hashContenido, cert.activo);
    }
}
