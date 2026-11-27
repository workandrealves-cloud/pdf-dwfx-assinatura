@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Ferramentas PDF e DWFx - projetos

rem =============================================================
rem  Ferramenta unica para os PDFs e DWFx de uma pasta e subpastas:
rem   [1] Verificar   - PDF/A, assinaturas, VALIDADE e unidades DWFx
rem   [2] Limpar      - remover assinaturas e retirar PDF/A (PDF)
rem   [3] Converter   - para PDF/A, para arquivo
rem   [4] Assinar     - TODOS os PDF e DWFx da pasta (massivo)
rem   [5] Fluxo completo - PDF: limpar, PDF/A, assinar
rem                        DWFx: corrigir unidades, assinar; e verificar
rem   [6] Mudar a pasta ou ficheiros
rem   [7] Dependencias - verificar e instalar tudo o que falta
rem   [8] Corrigir DWFx - unidades metros / precisao 0.00
rem   [0] Sair
rem  Assinatura dos DWFx: feita pelo Windows (System.IO.Packaging), no
rem  mesmo formato do Autodesk Design Review, com o MESMO certificado
rem  escolhido para os PDF (tem de estar no Windows: Cartao de Cidadao
rem  com a Autenticacao.gov instalada, ou o ficheiro .pfx).
rem  O menu volta a aparecer no fim de cada operacao e o alvo fica
rem  guardado, para encadeares varias operacoes sem repetir o caminho.
rem  USO: arrastar a PASTA ou ficheiros para cima deste .bat, ou
rem       pdf_ferramentas.bat "C:\caminho\da\pasta"
rem  SEGURANCA: antes de alterar, cada original e copiado para uma
rem       pasta _ORIGINAIS_...(data). A verificacao nao altera nada.
rem =============================================================

rem ---------- [1] Python ----------
rem Versao descarregada se nao houver Python. Impressao digital SHA-256 publicada em
rem https://www.python.org/downloads/release/python-3147/  (instalador Windows 64-bit)
set "PYVER=3.14.7"
set "PYSHA=9d9eb2709ef81bf5cd30db3c2096bdbc4ea10087c22e62f27d356b36f6ae9649"
call :PROCURAR_PYTHON
if defined PYEXE goto :TEM_PYTHON

echo.
echo  [!] Python nao encontrado. E preciso para tudo o resto.
set "INSTPY="
set /p "INSTPY=Descarregar e instalar o Python %PYVER% agora, so para este utilizador? S/N: "
if /I not "!INSTPY!"=="S" goto :PY_MANUAL
set "PYURL=https://www.python.org/ftp/python/%PYVER%/python-%PYVER%-amd64.exe"
set "PYINST=%TEMP%\python-%PYVER%-amd64.exe"
if exist "%PYINST%" del "%PYINST%" >nul 2>nul
echo.
echo  A descarregar de python.org, cerca de 32 MB...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%PYURL%' -OutFile '%PYINST%' -UseBasicParsing; exit 0 } catch { exit 1 }"
if not errorlevel 1 if exist "%PYINST%" goto :PY_VERIFICAR
rem download incompleto: apagar o parcial antes de tentar de outra forma
if exist "%PYINST%" del "%PYINST%" >nul 2>nul
where curl >nul 2>nul
if errorlevel 1 goto :PY_SEM_DOWNLOAD
echo  A tentar outra vez com o curl do Windows...
curl -L --fail -o "%PYINST%" "%PYURL%"
if errorlevel 1 goto :PY_CURL_FALHOU
if exist "%PYINST%" goto :PY_VERIFICAR

:PY_CURL_FALHOU
if exist "%PYINST%" del "%PYINST%" >nul 2>nul
goto :PY_SEM_DOWNLOAD

:PY_VERIFICAR
echo  A confirmar que o ficheiro e o original da python.org, SHA-256...
powershell -NoProfile -Command "if ((Get-FileHash -Algorithm SHA256 -LiteralPath '%PYINST%').Hash -eq '%PYSHA%') { exit 0 } else { exit 1 }"
if not errorlevel 1 goto :PY_INSTALAR
echo.
echo  [ERRO] O ficheiro descarregado NAO corresponde ao publicado pela python.org.
echo         Pode estar corrompido ou adulterado. Por seguranca nao o vou executar.
del "%PYINST%" >nul 2>nul
goto :PY_MANUAL

:PY_INSTALAR
echo  Ficheiro confirmado.
echo  A instalar o Python %PYVER% para este utilizador, sem janelas. Demora 1 a 3 minutos...
"%PYINST%" /quiet InstallAllUsers=0 InstallLauncherAllUsers=0 PrependPath=1 Include_launcher=1 Include_test=0
call :PROCURAR_PYTHON
if not defined PYEXE goto :PY_FALHOU_INSTALAR
del "%PYINST%" >nul 2>nul
echo  Python instalado: !PYEXE!
echo  Continuo ja, sem ser preciso fechar e reabrir a janela.
goto :TEM_PYTHON

:PY_FALHOU_INSTALAR
echo.
echo  [ERRO] A instalacao nao terminou como esperado.
goto :PY_MANUAL

:PY_SEM_DOWNLOAD
echo.
echo  [ERRO] Nao consegui descarregar o instalador. Verifica a ligacao a internet.

:PY_MANUAL
echo.
echo  Instala a mao em https://www.python.org/downloads/windows/
echo  Durante a instalacao marca "Add python.exe to PATH" e depois volta a abrir este programa.
echo.
pause
exit /b 1

rem ---------- procurar um Python que funcione de facto ----------
rem O Windows traz um falso "python.exe" que so abre a Loja: por isso
rem cada candidato e posto a correr antes de ser aceite.
:PROCURAR_PYTHON
set "PYEXE="
py -3 -c "import sys" >nul 2>nul
if not errorlevel 1 set "PYEXE=py -3"
if defined PYEXE goto :eof
python -c "import sys" >nul 2>nul
if not errorlevel 1 set "PYEXE=python"
if defined PYEXE goto :eof
rem instalacoes que nao ficaram no PATH: primeiro para todos, depois deste utilizador
for /d %%D in ("%ProgramFiles%\Python3*") do if exist "%%D\python.exe" set PYEXE="%%D\python.exe"
for /d %%D in ("%LocalAppData%\Programs\Python\Python3*") do if exist "%%D\python.exe" set PYEXE="%%D\python.exe"
goto :eof

:TEM_PYTHON
set "FERR_BAT_DIR=%~dp0"
rem ---------- [2] Extrair o motor Python embebido, uma vez so ----------
set "PYSCRIPT=%TEMP%\pdf_ferr_%RANDOM%%RANDOM%.py"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t = Get-Content -Raw -LiteralPath '%~f0'; $k = '::PYTHON_BEGIN::'; $i = $t.LastIndexOf($k); $p = $t.Substring($i + $k.Length); [IO.File]::WriteAllText('%PYSCRIPT%', $p, (New-Object System.Text.UTF8Encoding $false))"
if exist "%PYSCRIPT%" goto :MOTOR_PRONTO
echo [ERRO] Nao consegui preparar o motor de processamento.
pause
exit /b 1

:MOTOR_PRONTO
rem ---------- [3] Se faltarem dependencias, propoe instalar todas ----------
%PYEXE% -c "import pikepdf, pyhanko, pkcs11" 1>nul 2>nul
if not errorlevel 1 goto :DEPS_GS
echo.
echo  Faltam dependencias. Vou mostrar quais e posso instalar tudo.
%PYEXE% "%PYSCRIPT%" 7
goto :DEPS_FIM

:DEPS_GS
where gswin64c >nul 2>nul
if not errorlevel 1 goto :DEPS_FIM
where gswin32c >nul 2>nul
if not errorlevel 1 goto :DEPS_FIM
if exist "%ProgramFiles%\gs\*" goto :DEPS_FIM
echo.
echo  Nota: Ghostscript nao encontrado. So e preciso para converter para PDF/A.
echo  Instala-o pela opcao [7] do menu.

:DEPS_FIM
set "TEMARGS=0"
if not "%~1"=="" set "TEMARGS=1"
set "ALVO="

rem ===================== CICLO DO MENU =====================
:MENU
set "PART="
set "GSEXE="
set "MODE="
set "OK="
echo.
echo  ============= FERRAMENTAS PDF e DWFx =============
echo    [1] Verificar   - PDF/A, assinaturas, validade, unidades DWFx
echo    [2] Limpar      - remover assinaturas e retirar PDF/A
echo    [3] Converter   - para PDF/A, para arquivo
echo    [4] Assinar     - TODOS os PDF e DWFx da pasta
echo    [5] Fluxo completo - limpar, PDF/A, corrigir DWFx, assinar
echo    [6] Mudar a pasta ou ficheiros
echo    [7] Dependencias - verificar e instalar tudo o que falta
echo    [8] Corrigir DWFx - unidades metros / precisao 0.00
echo    [0] Sair
echo  ==================================================
if "%TEMARGS%"=="1" echo    Alvo: itens arrastados para este ficheiro
if defined ALVO echo    Alvo: !ALVO!
echo.
set /p "MODE=Opcao 0-8: "
if "%MODE%"=="0" goto :SAIR
if "%MODE%"=="1" goto :GETTARGET
if "%MODE%"=="2" goto :GETTARGET
if "%MODE%"=="3" goto :SETUP_PDFA
if "%MODE%"=="4" goto :SETUP_SIGN
if "%MODE%"=="5" goto :SETUP_PDFA
if "%MODE%"=="6" goto :MUDAR_ALVO
if "%MODE%"=="7" goto :DEPENDENCIAS
if "%MODE%"=="8" goto :GETTARGET
if "%MODE%"=="" goto :MENU
echo  Opcao invalida.
goto :MENU

rem ---------- dependencias ----------
:DEPENDENCIAS
echo.
%PYEXE% "%PYSCRIPT%" 7
goto :FIMOP

rem ---------- mudar alvo ----------
:MUDAR_ALVO
set "TEMARGS=0"
set "ALVO="
echo.
set /p "ALVO=Arrasta a PASTA ou ficheiro para aqui e Enter: "
set "ALVO=!ALVO:"=!"
goto :MENU

rem ---------- nivel de PDF/A ----------
:SETUP_PDFA
echo.
echo  Nivel de PDF/A:
echo    [1] PDF/A-1b
echo    [2] PDF/A-2b   recomendado
echo    [3] PDF/A-3b
set "LVL="
set /p "LVL=Nivel 1/2/3 [2]: "
set "PART=2"
if "%LVL%"=="1" set "PART=1"
if "%LVL%"=="3" set "PART=3"
if "%MODE%"=="5" goto :SETUP_SIGN
goto :GETTARGET

rem ---------- assinatura: confirmar biblioteca ----------
:SETUP_SIGN
%PYEXE% -c "import pyhanko" 1>nul 2>nul
if errorlevel 1 goto :SEM_PYHANKO
goto :GETTARGET

:SEM_PYHANKO
echo.
echo  [ERRO] Falta a biblioteca de assinatura, o pyHanko.
echo  Escolhe a opcao [7] do menu para instalar tudo o que falta.
goto :FIMOP

rem ---------- escolher alvo e executar ----------
:GETTARGET
echo.
if "%TEMARGS%"=="1" goto :CORRER_ARGS
if not defined ALVO goto :PEDIR_ALVO
set "MUD="
set /p "MUD=Usar o mesmo alvo? S/N [S]: "
if /I "!MUD!"=="N" set "ALVO="
if defined ALVO goto :CONFIRMAR

:PEDIR_ALVO
set "ALVO="
set /p "ALVO=Arrasta a PASTA ou ficheiro para aqui e Enter: "
set "ALVO=!ALVO:"=!"
if not defined ALVO goto :SEM_ALVO

:CONFIRMAR
if "%MODE%"=="1" goto :CORRER
set "OK="
set /p "OK=Confirmar? S/N: "
if /I not "!OK!"=="S" goto :CANCELADO

:CORRER
echo.
%PYEXE% "%PYSCRIPT%" "!MODE!" "!PART!" "!GSEXE!" "!ALVO!"
goto :FIMOP

:CORRER_ARGS
if "%MODE%"=="1" goto :CORRER_ARGS_JA
set "OK="
set /p "OK=Confirmar processamento dos itens arrastados? S/N: "
if /I not "!OK!"=="S" goto :CANCELADO

:CORRER_ARGS_JA
echo.
%PYEXE% "%PYSCRIPT%" "!MODE!" "!PART!" "!GSEXE!" %*
goto :FIMOP

:SEM_ALVO
echo  Nada indicado.
goto :FIMOP

:CANCELADO
echo  Cancelado.
goto :FIMOP

:FIMOP
echo.
echo  ---------------------------------------------
echo  Prima uma tecla para voltar ao menu. Para fechar, escolhe [0].
pause >nul
goto :MENU

:SAIR
if exist "%PYSCRIPT%" del "%PYSCRIPT%" >nul 2>nul
echo.
echo  Ate a proxima.
echo.
exit /b 0

::PYTHON_BEGIN::
# -*- coding: utf-8 -*-
# Ferramentas PDF (pasta e subpastas):
#   modo 1: remover assinaturas (mantendo campo assinavel) + retirar PDF/A   [pikepdf]
#   modo 2: converter para PDF/A                                             [Ghostscript]
#   modo 3: assinar digitalmente com certificado .pfx/.p12                   [pyHanko]
# Uso: pdf_ferramentas.py <modo> <part> <gs_exe> <alvo> [alvo2 ...]
import sys, os, shutil, datetime, base64, subprocess, tempfile
try:
    import pikepdf
    from pikepdf import Array
except Exception:          # sem pikepdf ainda: so a opcao de dependencias funciona
    pikepdf = None
    Array = list

PDFA_NS = "{http://www.aiim.org/pdfa/ns/id/}"
TMP_CLEAN = ".__tmp_limpo__"
TMP_PDFA = ".__tmp_pdfa__"
TMP_SIGN = ".__tmp_assinado__"
SRGB_ICC_B64 = "AAAKEAAAAAACEAAAbW50clJHQiBYWVogAAAAAAAAAAAAAAAAYWNzcEFQUEwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPbWAAEAAAAA0y0AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKZGVzYwAAAPwAAAB8Y3BydAAAAXgAAAAod3RwdAAAAaAAAAAUYmtwdAAAAbQAAAAUclhZWgAAAcgAAAAUZ1hZWgAAAdwAAAAUYlhZWgAAAfAAAAAUclRSQwAAAgQAAAgMZ1RSQwAAAgQAAAgMYlRSQwAAAgQAAAgMZGVzYwAAAAAAAAAiQXJ0aWZleCBTb2Z0d2FyZSBzUkdCIElDQyBQcm9maWxlAAAAAAAAAAAAAAAiQXJ0aWZleCBTb2Z0d2FyZSBzUkdCIElDQyBQcm9maWxlAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHRleHQAAAAAQ29weXJpZ2h0IEFydGlmZXggU29mdHdhcmUgMjAxMQBYWVogAAAAAAAA81EAAQAAAAEWzFhZWiAAAAAAAAAAAAAAAAAAAAAAWFlaIAAAAAAAAG+iAAA49QAAA5BYWVogAAAAAAAAYpkAALeFAAAY2lhZWiAAAAAAAAAkoAAAD4QAALbPY3VydgAAAAAAAAQAAAAABQAKAA8AFAAZAB4AIwAoAC0AMgA3ADsAQABFAEoATwBUAFkAXgBjAGgAbQByAHcAfACBAIYAiwCQAJUAmgCfAKQAqQCuALIAtwC8AMEAxgDLANAA1QDbAOAA5QDrAPAA9gD7AQEBBwENARMBGQEfASUBKwEyATgBPgFFAUwBUgFZAWABZwFuAXUBfAGDAYsBkgGaAaEBqQGxAbkBwQHJAdEB2QHhAekB8gH6AgMCDAIUAh0CJgIvAjgCQQJLAlQCXQJnAnECegKEAo4CmAKiAqwCtgLBAssC1QLgAusC9QMAAwsDFgMhAy0DOANDA08DWgNmA3IDfgOKA5YDogOuA7oDxwPTA+AD7AP5BAYEEwQgBC0EOwRIBFUEYwRxBH4EjASaBKgEtgTEBNME4QTwBP4FDQUcBSsFOgVJBVgFZwV3BYYFlgWmBbUFxQXVBeUF9gYGBhYGJwY3BkgGWQZqBnsGjAadBq8GwAbRBuMG9QcHBxkHKwc9B08HYQd0B4YHmQesB78H0gflB/gICwgfCDIIRghaCG4IggiWCKoIvgjSCOcI+wkQCSUJOglPCWQJeQmPCaQJugnPCeUJ+woRCicKPQpUCmoKgQqYCq4KxQrcCvMLCwsiCzkLUQtpC4ALmAuwC8gL4Qv5DBIMKgxDDFwMdQyODKcMwAzZDPMNDQ0mDUANWg10DY4NqQ3DDd4N+A4TDi4OSQ5kDn8Omw62DtIO7g8JDyUPQQ9eD3oPlg+zD88P7BAJECYQQxBhEH4QmxC5ENcQ9RETETERTxFtEYwRqhHJEegSBxImEkUSZBKEEqMSwxLjEwMTIxNDE2MTgxOkE8UT5RQGFCcUSRRqFIsUrRTOFPAVEhU0FVYVeBWbFb0V4BYDFiYWSRZsFo8WshbWFvoXHRdBF2UXiReuF9IX9xgbGEAYZRiKGK8Y1Rj6GSAZRRlrGZEZtxndGgQaKhpRGncanhrFGuwbFBs7G2MbihuyG9ocAhwqHFIcexyjHMwc9R0eHUcdcB2ZHcMd7B4WHkAeah6UHr4e6R8THz4faR+UH78f6iAVIEEgbCCYIMQg8CEcIUghdSGhIc4h+yInIlUigiKvIt0jCiM4I2YjlCPCI/AkHyRNJHwkqyTaJQklOCVoJZclxyX3JicmVyaHJrcm6CcYJ0kneierJ9woDSg/KHEooijUKQYpOClrKZ0p0CoCKjUqaCqbKs8rAis2K2krnSvRLAUsOSxuLKIs1y0MLUEtdi2rLeEuFi5MLoIuty7uLyQvWi+RL8cv/jA1MGwwpDDbMRIxSjGCMbox8jIqMmMymzLUMw0zRjN/M7gz8TQrNGU0njTYNRM1TTWHNcI1/TY3NnI2rjbpNyQ3YDecN9c4FDhQOIw4yDkFOUI5fzm8Ofk6Njp0OrI67zstO2s7qjvoPCc8ZTykPOM9Ij1hPaE94D4gPmA+oD7gPyE/YT+iP+JAI0BkQKZA50EpQWpBrEHuQjBCckK1QvdDOkN9Q8BEA0RHRIpEzkUSRVVFmkXeRiJGZ0arRvBHNUd7R8BIBUhLSJFI10kdSWNJqUnwSjdKfUrESwxLU0uaS+JMKkxyTLpNAk1KTZNN3E4lTm5Ot08AT0lPk0/dUCdQcVC7UQZRUFGbUeZSMVJ8UsdTE1NfU6pT9lRCVI9U21UoVXVVwlYPVlxWqVb3V0RXklfgWC9YfVjLWRpZaVm4WgdaVlqmWvVbRVuVW+VcNVyGXNZdJ114XcleGl5sXr1fD19hX7NgBWBXYKpg/GFPYaJh9WJJYpxi8GNDY5dj62RAZJRk6WU9ZZJl52Y9ZpJm6Gc9Z5Nn6Wg/aJZo7GlDaZpp8WpIap9q92tPa6dr/2xXbK9tCG1gbbluEm5rbsRvHm94b9FwK3CGcOBxOnGVcfByS3KmcwFzXXO4dBR0cHTMdSh1hXXhdj52m3b4d1Z3s3gReG54zHkqeYl553pGeqV7BHtje8J8IXyBfOF9QX2hfgF+Yn7CfyN/hH/lgEeAqIEKgWuBzYIwgpKC9INXg7qEHYSAhOOFR4Wrhg6GcobXhzuHn4gEiGmIzokziZmJ/opkisqLMIuWi/yMY4zKjTGNmI3/jmaOzo82j56QBpBukNaRP5GokhGSepLjk02TtpQglIqU9JVflcmWNJaflwqXdZfgmEyYuJkkmZCZ/JpomtWbQpuvnByciZz3nWSd0p5Anq6fHZ+Ln/qgaaDYoUehtqImopajBqN2o+akVqTHpTilqaYapoum/adup+CoUqjEqTepqaocqo+rAqt1q+msXKzQrUStuK4trqGvFq+LsACwdbDqsWCx1rJLssKzOLOutCW0nLUTtYq2AbZ5tvC3aLfguFm40blKucK6O7q1uy67p7whvJu9Fb2Pvgq+hL7/v3q/9cBwwOzBZ8Hjwl/C28NYw9TEUcTOxUvFyMZGxsPHQce/yD3IvMk6ybnKOMq3yzbLtsw1zLXNNc21zjbOts83z7jQOdC60TzRvtI/0sHTRNPG1EnUy9VO1dHWVdbY11zX4Nhk2OjZbNnx2nba+9uA3AXcit0Q3ZbeHN6i3ynfr+A24L3hROHM4lPi2+Nj4+vkc+T85YTmDeaW5x/nqegy6LzpRunQ6lvq5etw6/vshu0R7ZzuKO6070DvzPBY8OXxcvH/8ozzGfOn9DT0wvVQ9d72bfb794r4Gfio+Tj5x/pX+uf7d/wH/Jj9Kf26/kv+3P9t//8="

# ===================== EXTRA: validade dos PDF + unidades DWFx =====================
# ---------------------------------------------------------------------------
# extra.py - port (Python) das funcoes de verificar_pdf.bat (seccao PowerShell)
#   encontrar_pdftotext / pdf_texto / get_validade / pdf_validade
#   dwfx_folhas / dwfx_reparar
# Fonte 100% ASCII (caracteres nao-ASCII apenas via escapes \uXXXX).
# Apenas stdlib.
# ---------------------------------------------------------------------------
import datetime
import os
import re
import subprocess
import sys
import tempfile
import time
import unicodedata
import uuid
import base64
import calendar
import zipfile
import warnings


# ---------------------------------------------------------------------------
# Emulacao das classes de caracteres do .NET Framework (PowerShell 5.1).
# .NET trabalha em UTF-16: \w e \d nunca casam caracteres fora do BMP (pares
# substitutos). .NET \w = [\p{L}\p{Mn}\p{Nd}\p{Pc}], \d = \p{Nd},
# \s = [\f\n\r\t\v\x85\p{Z}]. Python \w difere (inclui No/Nl, exclui Mn, etc.).
# ---------------------------------------------------------------------------
def _cls_bmp(cats):
    rng = []
    start = prev = None
    for cp in range(0x10000):
        if 0xD800 <= cp <= 0xDFFF:
            ok = False
        else:
            ok = unicodedata.category(chr(cp)) in cats
        if ok:
            if start is None:
                start = cp
            prev = cp
        elif start is not None:
            rng.append((start, prev))
            start = None
    if start is not None:
        rng.append((start, prev))
    out = []
    for a, b in rng:
        if a == b:
            out.append('\\u%04x' % a)
        else:
            out.append('\\u%04x-\\u%04x' % (a, b))
    return '[' + ''.join(out) + ']'


_NW = _cls_bmp(('Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Mn', 'Nd', 'Pc'))   # .NET \w
_ND = _cls_bmp(('Nd',))                                            # .NET \d
_NS = '[\\t\\n\\v\\f\\r \\x85\\xa0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000]'  # .NET \s
_NET_WS = '\t\n\v\f\r \x85\xa0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'  # String.Trim()


def _rx(p, ci=False):
    """Compila padrao escrito com <<W>> <<D>> <<S>> (semantica .NET de \\w \\d \\s).
    ci=True emula (?i) do .NET: cada letra literal casa os caracteres cujo
    ToLower() e essa letra (re.IGNORECASE do Python aceitaria tambem U+0131/U+017F)."""
    if ci:
        p = _ci_pattern(p)
    p = p.replace('<<W>>', _NW).replace('<<D>>', _ND).replace('<<S>>', _NS)
    return re.compile(p)


_LOWER_MAP = None


def _ci_variants(c):
    global _LOWER_MAP
    if _LOWER_MAP is None:
        mp = {}
        for cp in range(0x10000):
            if 0xD800 <= cp <= 0xDFFF:
                continue
            x = chr(cp)
            lo = x.lower()
            if len(lo) != 1:
                lo = 'i' if cp == 0x130 else x
            mp.setdefault(lo, set()).add(x)
        _LOWER_MAP = mp
    lo = c.lower()
    if len(lo) != 1:
        lo = c
    return _LOWER_MAP.get(lo, set()) | {c}


def _ci_pattern(p):
    # Converte letras literais (fora e dentro de [...]) em classes com as variantes.
    def esc(ch):
        return '\\u%04x' % ord(ch)

    def lit(i):
        # devolve (caracter, novo_i) para literal simples ou escape \uXXXX / \xXX
        if p[i] == '\\':
            if p[i + 1] == 'u':
                return chr(int(p[i + 2:i + 6], 16)), i + 6
            if p[i + 1] == 'x':
                return chr(int(p[i + 2:i + 4], 16)), i + 4
            return None, i
        return p[i], i + 1

    out = []
    i = 0
    while i < len(p):
        if p.startswith('<<', i):
            j = p.index('>>', i) + 2
            out.append(p[i:j])
            i = j
        elif p[i] == '[':
            j = p.index(']', i + 1)
            chars = set()
            k = i + 1
            while k < j:
                ch, k2 = lit(k)
                if ch is None:
                    raise ValueError('classe nao suportada')
                chars |= _ci_variants(ch) if ch.isalpha() else {ch}
                k = k2
            out.append('[' + ''.join(esc(ch) for ch in sorted(chars)) + ']')
            i = j + 1
        elif p[i] == '\\':
            ch, k2 = lit(i)
            if ch is not None and ch.isalpha():
                out.append('[' + ''.join(esc(x) for x in sorted(_ci_variants(ch))) + ']')
                i = k2
            else:
                out.append(p[i:i + 2])
                i += 2
        elif p[i].isalpha() and not (i >= 2 and p[i - 2:i] == '(?'):
            out.append('[' + ''.join(esc(x) for x in sorted(_ci_variants(p[i]))) + ']')
            i += 1
        else:
            out.append(p[i])
            i += 1
    return ''.join(out)


def _net_len(s):
    # String.Length do .NET = unidades UTF-16
    return len(s.encode('utf-16-le', 'surrogatepass')) // 2


def _net_trim(s):
    return s.strip(_NET_WS)


def _ps_int(s):
    # [int]'...' do PowerShell: so aceita digitos ASCII (nao aceita digitos arabes etc.)
    s = s.strip()
    if not s or not s.isascii() or not s.isdigit():
        raise ValueError(s)
    v = int(s)
    if v > 2147483647:
        raise OverflowError(s)
    return v


def _ps_sorted(items):
    """Sort-Object do PowerShell: comparacao cultural, sem distinguir maiusculas."""
    items = list(items)
    try:
        import ctypes
        import functools
        f = ctypes.windll.kernel32.CompareStringEx
        f.argtypes = [ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_wchar_p, ctypes.c_int,
                      ctypes.c_wchar_p, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
        f.restype = ctypes.c_int

        def cmp(a, b):
            r = f(None, 1, a, -1, b, -1, None, None, None)   # NORM_IGNORECASE
            if r == 0:
                raise OSError('CompareStringEx')
            return r - 2
        return sorted(items, key=functools.cmp_to_key(cmp))
    except Exception:
        return sorted(items, key=lambda s: (s.lower(), s))


def _decode_bom_utf8(b):
    # StreamReader(stream): UTF-8 por omissao, com detecao de BOM
    if b[:4] == b'\xff\xfe\x00\x00':
        return b[4:].decode('utf-32-le', 'replace')
    if b[:4] == b'\x00\x00\xfe\xff':
        return b[4:].decode('utf-32-be', 'replace')
    if b[:2] == b'\xff\xfe':
        return b[2:].decode('utf-16-le', 'replace')
    if b[:2] == b'\xfe\xff':
        return b[2:].decode('utf-16-be', 'replace')
    if b[:3] == b'\xef\xbb\xbf':
        b = b[3:]
    return b.decode('utf-8', 'replace')


# ---------------------------------------------------------------------------
# 1. pdftotext
# ---------------------------------------------------------------------------
def encontrar_pdftotext(pasta_extra=None):
    """Find-PdfToText: PATH (Get-Command; sem procurar na pasta atual),
    depois pasta_extra\\pdftotext.exe, poppler\\bin, poppler\\Library\\bin."""
    nome = 'pdftotext.exe'
    for d in os.environ.get('PATH', '').split(os.pathsep):
        d = d.strip().strip('"')
        if not d:
            continue
        p = os.path.join(d, nome)
        if os.path.isfile(p):
            return os.path.abspath(p)
    if pasta_extra:
        for p in (os.path.join(pasta_extra, nome),
                  os.path.join(pasta_extra, 'poppler', 'bin', nome),
                  os.path.join(pasta_extra, 'poppler', 'Library', 'bin', nome)):
            if os.path.isfile(p):
                return p
    return None


def pdf_texto(caminho, pdftotext_exe):
    """Get-PdfTexto: pdftotext -enc UTF-8 -layout para ficheiro temporario; '' se falhar."""
    if not pdftotext_exe:
        return ''
    fd, txt = tempfile.mkstemp(prefix='vrf_', suffix='.txt')
    os.close(fd)
    try:
        os.remove(txt)          # o PS testa se o pdftotext criou o ficheiro
    except OSError:
        pass
    try:
        try:
            subprocess.run([pdftotext_exe, '-enc', 'UTF-8', '-layout', caminho, txt],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=120)
        except Exception:
            return ''
        if os.path.isfile(txt):
            try:
                with open(txt, 'rb') as fh:
                    return _decode_bom_utf8(fh.read())
            except OSError:
                return ''
        return ''
    finally:
        try:
            os.remove(txt)
        except OSError:
            pass


# ---------------------------------------------------------------------------
# 3. Get-Validade
# ---------------------------------------------------------------------------
_MESES = {'janeiro': 1, 'fevereiro': 2, 'marco': 3, 'mar\u00e7o': 3, 'abril': 4, 'maio': 5,
          'junho': 6, 'julho': 7, 'agosto': 8, 'setembro': 9, 'outubro': 10,
          'novembro': 11, 'dezembro': 12}

_P1 = _rx(r'(<<D>>{2}[-/]<<D>>{2}[-/]<<D>>{4})<<S>>+a<<S>>+(<<D>>{2}[-/]<<D>>{2}[-/]<<D>>{4})')
_P2 = _rx(r'(?:v[a\u00e1]lid[oa]<<S>>+at[e\u00e9]|termo<<S>>+(?:em|a))<<S>>+(<<D>>{1,2})<<S>>+de<<S>>+(<<W>>+)<<S>>+de<<S>>+(<<D>>{4})', ci=True)
_P3 = _rx(r'(?:v[a\u00e1]lid[oa]<<S>>+at[e\u00e9]|termo<<S>>+(?:em|a))<<S>>+(<<D>>{2}[-/]<<D>>{2}[-/]<<D>>{4})', ci=True)
_P4 = _rx(r'v[a\u00e1]lid[oa]<<S>>+(?:pelo<<S>>+prazo<<S>>+de|por)<<S>>+(<<D>>+)<<S>>+(anos?|m[e\u00ea]s(?:es)?|dias?)', ci=True)
_E1 = _rx(r'[A-Za-z\u00c0-\u00ff]+,<<S>>+(<<D>>{1,2})<<S>>+de<<S>>+(<<W>>+)<<S>>+de<<S>>+(<<D>>{4})')
_E2 = _rx(r'(<<D>>{1,2})<<S>>+de<<S>>+(<<W>>+)<<S>>+de<<S>>+(<<D>>{4})')


def _parse_num(s):
    p = s.replace('/', '-').split('-')
    try:
        return datetime.date(_ps_int(p[2]), _ps_int(p[1]), _ps_int(p[0]))
    except Exception:
        return None


def _parse_ext(dia, mes, ano):
    # $MESES[$mes.ToLower()] : Hashtable do PS compara com CurrentCultureIgnoreCase
    # (ex.: 'marc' + U+0327 + 'o' == 'mar\u00e7o'); NFC aproxima isso.
    m = _MESES.get(unicodedata.normalize('NFC', mes).lower())
    if not m:
        return None
    try:
        return datetime.date(_ps_int(ano), m, _ps_int(dia))
    except Exception:
        return None


def _add_years(d, n):
    y = d.year + n
    if y > 9999:
        return None
    day = min(d.day, calendar.monthrange(y, d.month)[1])
    return datetime.date(y, d.month, day)


def _add_months(d, n):
    if n > 120000:
        return None
    t = d.year * 12 + (d.month - 1) + n
    y, mo = divmod(t, 12)
    mo += 1
    if y > 9999:
        return None
    day = min(d.day, calendar.monthrange(y, mo)[1])
    return datetime.date(y, mo, day)


def _add_days(d, n):
    try:
        return d + datetime.timedelta(days=n)
    except (OverflowError, ValueError):
        return None


def get_validade(texto):
    """Extrai a data de fim de validade do texto, ou None."""
    t = texto or ''
    m = _P1.search(t)
    if m:
        d = _parse_num(m.group(2))
        if d:
            return d
    m = _P2.search(t)
    if m:
        d = _parse_ext(m.group(1), m.group(2), m.group(3))
        if d:
            return d
    m = _P3.search(t)
    if m:
        d = _parse_num(m.group(1))
        if d:
            return d
    m = _P4.search(t)
    if m:
        try:
            n = _ps_int(m.group(1))
        except Exception:
            n = 0       # no PS a conversao falha, $n fica $null -> AddX(0)
        u = m.group(2)[:1].lower()     # anos? / m[ee^]s(es)? / dias?
        e = _E1.search(t)
        if not e:
            e = _E2.search(t)
        if e:
            de = _parse_ext(e.group(1), e.group(2), e.group(3))
            if de:
                if u == 'a':
                    return _add_years(de, n)
                elif u == 'm':
                    return _add_months(de, n)
                elif u == 'd':
                    return _add_days(de, n)
    return None


def pdf_validade(caminho, pdftotext_exe):
    """-> (date|None, sem_texto)"""
    tx = pdf_texto(caminho, pdftotext_exe)
    if _net_len(_net_trim(tx)) < 20:
        return (None, True)
    return (get_validade(tx), False)


# ---------------------------------------------------------------------------
# DWFx
# ---------------------------------------------------------------------------
_ALVO = (('Units', '8'), ('DimFormat', '8'), ('angleUnits', '14'),
         ('measurePrecisionDecimal', '3'), ('measurePrecisionFractional', '0'))
_RX_SEC = re.compile(r'(dwf/documents/[^/]+/sections/com\.autodesk\.dwf\.ePlot_[^/]+)/')
_RX_DOCROOT = re.compile(r'(dwf/documents/[^/]+)/')
_RX_MARKUP = _rx(r'<MarkupPrivate(?!<<W>>)[^>]*>')
_RX_PAGENAME = _rx(r'<ePlot:Page[^>]*(?<!<<W>>)name="([^"]*)"')
_RX_UNITS_V = _rx(r'(?<!<<W>>)Units="([^"]*)"')
_RX_PREC_V = _rx(r'(?<!<<W>>)measurePrecisionDecimal="([^"]*)"')
_RX_TAG_END = _rx(r'<<S>>*/><<S>>*$')


def _rx_attr(k):
    return _rx(r'(?<!<<W>>)' + re.escape(k) + '="')


def _abrir_zip(caminho):
    try:
        return zipfile.ZipFile(caminho, 'r')
    except Exception:
        return None


def dwfx_folhas(caminho):
    """Get-DwfxFolhas -> {"assinado": bool, "folhas": [{"nome","unidades_unknown","precisao_auto"}]}"""
    folhas = []
    assinado = False
    z = _abrir_zip(caminho)
    if z is None:
        return {"assinado": False, "folhas": folhas}
    try:
        entries = z.infolist()
        for e in entries:
            fn = e.filename.lower()
            if ('_xmlsignatures/' in fn or 'digital-signature/' in fn
                    or fn.endswith('.psdsxs') or fn.endswith('.psdsor')):
                assinado = True
        secs = {}
        for e in entries:
            m = _RX_SEC.search(e.filename)
            if m:
                secs.setdefault(m.group(1).lower(), m.group(1))
        for sec in _ps_sorted(secs.values()):
            nome = '?'
            alvo = (sec + '/descriptor.xml').lower()
            desc = None
            for e in entries:
                if e.filename.lower() == alvo:
                    desc = e
                    break
            if desc is not None:
                try:
                    d = _decode_bom_utf8(z.read(desc))
                    mn = _RX_PAGENAME.search(d)
                    if mn:
                        nome = mn.group(1)
                except Exception:
                    pass
            mp = None
            for e in entries:
                if (e.filename.startswith(sec + '/') and e.filename.lower().endswith('.xml')
                        and e.file_size < 20000):
                    try:
                        txt = _decode_bom_utf8(z.read(e))
                    except Exception:
                        continue
                    mm = _RX_MARKUP.search(txt)
                    if mm:
                        mp = mm.group(0)
                        break
            units_val = prec_val = None
            if mp:
                mu = _RX_UNITS_V.search(mp)
                if mu:
                    units_val = mu.group(1)
                mpd = _RX_PREC_V.search(mp)
                if mpd:
                    prec_val = mpd.group(1)
            folhas.append({"nome": nome,
                           "unidades_unknown": units_val in (None, '', '0'),
                           "precisao_auto": prec_val in (None, '')})
    finally:
        z.close()
    return {"assinado": assinado, "folhas": folhas}


def _guid_upper():
    return str(uuid.uuid4()).upper()


def dwfx_reparar(caminho):
    """Repair-DwfxLocal: corrige unidades/precisao (metros / 0.00) e remove a
    assinatura digital, no proprio ficheiro (escreve .new e substitui)."""
    sem = {"folhas": 0, "removeu_assin": False}
    z = _abrir_zip(caminho)
    if z is None:
        return sem
    # $bytes = @{} : chaves sem distincao de maiusculas -> dict por lower()
    ordem = []
    bts = {}
    try:
        for e in z.infolist():
            ordem.append(e.filename)
            bts[e.filename.lower()] = z.read(e)     # erro de leitura -> excecao (nao grava)
    finally:
        z.close()

    def B(n):
        return bts[n.lower()]

    def has(n):
        return n.lower() in bts

    def setb(n, v):
        bts[n.lower()] = v

    removeu = False
    sig = [n for n in ordem if 'package/services/digital-signature/' in n.lower()]
    if sig:
        removeu = True
        for s in sig:
            bts.pop(s.lower(), None)
            try:
                ordem.remove(s)
            except ValueError:
                pass
        if has('_rels/.rels'):
            r = B('_rels/.rels').decode('latin-1')
            setb('_rels/.rels', re.sub(r'<Relationship[^>]*digital-signature[^>]*/>', '', r).encode('latin-1'))
        if has('[Content_Types].xml'):
            ct = B('[Content_Types].xml').decode('latin-1')
            for x in ('psdsor', 'psdsxs', 'cer'):
                ct = re.sub('<Default Extension="' + x + '"[^>]*/>', '', ct)
            ct = re.sub(r'<Override[^>]*digital-signature[^>]*/>', '', ct)
            setb('[Content_Types].xml', ct.encode('latin-1'))

    docroot = None
    for n in ordem:
        m = _RX_DOCROOT.search(n)
        if m:
            docroot = m.group(1)
            break
    manifest_path = (docroot or '') + '/manifest.xml'
    manifest = None
    if has(manifest_path):
        manifest = B(manifest_path).decode('latin-1')

    secs = {}
    for n in ordem:
        m = _RX_SEC.search(n)
        if m:
            secs.setdefault(m.group(1).lower(), m.group(1))

    markup_tag = '<MarkupPrivate Version="13.0.0.82" CompatibleVersion="1.0.0.0"'
    for k, v in _ALVO:
        markup_tag += ' ' + k + '="' + v + '"'
    markup_tag += '/>'

    alteradas = 0
    novas = []
    for sec in _ps_sorted(secs.values()):
        mk_entry = mk_tag = None
        for n in ordem:
            if n.startswith(sec + '/') and n.lower().endswith('.xml') and len(B(n)) < 20000:
                t = B(n).decode('latin-1')
                m = _RX_MARKUP.search(t)
                if m:
                    mk_entry = n
                    mk_tag = m.group(0)
                    break
        if mk_entry:
            tem_u = _rx_attr('Units').search(mk_tag) is not None
            tem_p = _rx_attr('measurePrecisionDecimal').search(mk_tag) is not None
            if (not tem_u) or (not tem_p):
                novo = mk_tag
                for k, v in _ALVO:
                    if not _rx_attr(k).search(novo):
                        rep = ' ' + k + '="' + v + '"/>'
                        novo = _RX_TAG_END.sub(lambda _m, rep=rep: rep, novo)
                t = B(mk_entry).decode('latin-1')
                setb(mk_entry, t.replace(mk_tag, novo).encode('latin-1'))
                alteradas += 1
        else:
            part = sec + '/' + _guid_upper() + '.MUNIT.xml'
            mb = markup_tag.encode('latin-1')
            novas.append((part, mb))
            oid = base64.b64encode(uuid.uuid4().bytes_le).decode('ascii').rstrip('=')
            dp = sec + '/descriptor.xml'
            if has(dp):
                d = B(dp).decode('latin-1')
                ids = [int(x) for x in re.findall(r'internalId="dwfresource_([0-9]+)"', d)]
                nid = (max(ids) + 1) if ids else 1
                res = ('<ePlot:Resource role="markup private" mime="text/xml" href="/' + part +
                       '" title="Markup_private" size="' + str(len(mb)) + '" internalId="dwfresource_' +
                       str(nid) + '" objectId="' + oid + '"/>')
                setb(dp, d.replace('</ePlot:Resources>', res + '</ePlot:Resources>').encode('latin-1'))
            rp = sec + '/_rels/descriptor.xml.rels'
            if has(rp):
                r = B(rp).decode('latin-1')
                rel = ('<Relationship Target="/' + part + '" Id="_' + _guid_upper() +
                       '" Type="http://schemas.autodesk.com/dwfx/2007/relationships/requiredresource"/>')
                setb(rp, r.replace('</Relationships>', rel + '</Relationships>').encode('latin-1'))
            if manifest:
                partes = re.split('ePlot_', sec, flags=re.I)
                sg = partes[1] if len(partes) > 1 else ''
                last = manifest.rfind(sg) if sg else -1
                if last >= 0:
                    close = manifest.find('/>', last)
                    if close >= 0:
                        mres = '<dwf:Resource role="markup private" mime="text/xml" href="/' + part + '"/>'
                        manifest = manifest[:close + 2] + mres + manifest[close + 2:]
            alteradas += 1

    if alteradas == 0 and not removeu:
        return sem
    if manifest:
        setb(manifest_path, manifest.encode('latin-1'))
    for k, v in novas:
        ordem.append(k)
        setb(k, v)

    tmp = caminho + '.new'
    if os.path.exists(tmp):
        os.remove(tmp)
    agora = time.localtime()[:6]
    if agora[0] < 1980:
        agora = (1980, 1, 1, 0, 0, 0)
    try:
        with warnings.catch_warnings():
            warnings.simplefilter('ignore')      # nomes duplicados (como o .NET permite)
            with zipfile.ZipFile(tmp, 'w', zipfile.ZIP_DEFLATED) as zout:
                for nome in ordem:
                    zi = zipfile.ZipInfo(nome, date_time=agora)
                    zi.compress_type = zipfile.ZIP_DEFLATED
                    zi.external_attr = 0
                    zout.writestr(zi, B(nome))
        os.replace(tmp, caminho)
    except Exception:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise
    return {"folhas": alteradas, "removeu_assin": removeu}

# ===================== DWFx: assinatura pelo Windows =====================
import uuid, hashlib, json
import html as _html
DWFX_PS_B64 = "cGFyYW0oCiAgICBbc3RyaW5nXSRNb2RlID0gJycsCiAgICBbc3RyaW5nXSRUaHVtYnByaW50ID0gJycsCiAgICBbc3RyaW5nXSRQZnggPSAnJywKICAgIFtzdHJpbmddJExpc3RGaWxlID0gJycsCiAgICBbc3RyaW5nXSRJbiA9ICcnLAogICAgW3N0cmluZ10kSGFzaCA9ICdzaGExJwopCltDb25zb2xlXTo6T3V0cHV0RW5jb2RpbmcgPSBOZXctT2JqZWN0IFN5c3RlbS5UZXh0LlVURjhFbmNvZGluZyAkZmFsc2UKCiMgZHdmeF9zaWduLnBzMSAtIGFzc2luYXR1cmEgZGlnaXRhbCBkZSBmaWNoZWlyb3MgRFdGeCAocGFjb3RlcyBPUEMvWFBTKQojIE1vZG9zOgojICAgLU1vZGUgbGlzdAojICAgLU1vZGUgc2lnbiAoLVRodW1icHJpbnQgPGhleD4gfCAtUGZ4IDxmaWNoZWlybz4pIC1MaXN0RmlsZSA8ZmljaGVpcm8+IFstSGFzaCBzaGExfHNoYTI1Nl0KIyAgIC1Nb2RlIHZlcmlmeSAtSW4gPGZpY2hlaXJvPgojIEEgcGFzc3dvcmQgZG8gUEZYIGUgbGlkYSBkYSB2YXJpYXZlbCBkZSBhbWJpZW50ZSBEV0ZYX1BGWF9QVy4KCiRFcnJvckFjdGlvblByZWZlcmVuY2UgPSAnU3RvcCcKQWRkLVR5cGUgLUFzc2VtYmx5TmFtZSBXaW5kb3dzQmFzZQpBZGQtVHlwZSAtQXNzZW1ibHlOYW1lIFN5c3RlbS5TZWN1cml0eQoKJFNpZ1NlcnZpY2VzUHJlZml4ID0gJy9wYWNrYWdlL3NlcnZpY2VzL2RpZ2l0YWwtc2lnbmF0dXJlLycKCiMgU3lzdGVtLklPLlBhY2thZ2luZyAoV2luZG93c0Jhc2UpIHVzYSBJc29sYXRlZFN0b3JhZ2UgcGFyYSBidWZmZXJzIHRlbXBvcmFyaW9zIGRlIHBhcnRlcwojIGdyYW5kZXMgKD4gfjEwIE1CKSBxdWFuZG8gbyBwYWNvdGUgZXN0YSBhYmVydG8gZW0gUmVhZFdyaXRlLiBObyBQb3dlclNoZWxsIG8gQXBwRG9tYWluIG5hbwojIHRlbSBldmlkZW5jaWEgZSBpc3NvIGZhbGhhIGNvbSAiVW5hYmxlIHRvIGRldGVybWluZSB0aGUgaWRlbnRpdHkgb2YgZG9tYWluIi4gQXRyaWJ1aXIKIyBldmlkZW5jaWEgKFpvbmUgTXlDb21wdXRlciArIFVybCkgYW8gQXBwRG9tYWluIGF0dWFsIHJlc29sdmUuCmZ1bmN0aW9uIEVuYWJsZS1Jc29sYXRlZFN0b3JhZ2VFdmlkZW5jZSB7CiAgICB0cnkgewogICAgICAgICRwcm9iZU9rID0gJGZhbHNlCiAgICAgICAgdHJ5IHsKICAgICAgICAgICAgJHN0ID0gW1N5c3RlbS5JTy5Jc29sYXRlZFN0b3JhZ2UuSXNvbGF0ZWRTdG9yYWdlRmlsZV06OkdldFVzZXJTdG9yZUZvckRvbWFpbigpCiAgICAgICAgICAgICRzdC5DbG9zZSgpCiAgICAgICAgICAgICRwcm9iZU9rID0gJHRydWUKICAgICAgICB9IGNhdGNoIHt9CiAgICAgICAgaWYgKCRwcm9iZU9rKSB7IHJldHVybiB9CiAgICAgICAgJGV2ID0gTmV3LU9iamVjdCBTeXN0ZW0uU2VjdXJpdHkuUG9saWN5LkV2aWRlbmNlCiAgICAgICAgJGV2LkFkZEhvc3RFdmlkZW5jZSgoTmV3LU9iamVjdCBTeXN0ZW0uU2VjdXJpdHkuUG9saWN5LlpvbmUoW1N5c3RlbS5TZWN1cml0eS5TZWN1cml0eVpvbmVdOjpNeUNvbXB1dGVyKSkpCiAgICAgICAgJGV2LkFkZEhvc3RFdmlkZW5jZSgoTmV3LU9iamVjdCBTeXN0ZW0uU2VjdXJpdHkuUG9saWN5LlVybCgnZmlsZTovLy9kd2Z4X3NpZ24nKSkpCiAgICAgICAgJGZsZCA9IFtTeXN0ZW0uQXBwRG9tYWluXS5HZXRGaWVsZCgnX1NlY3VyaXR5SWRlbnRpdHknLCBbU3lzdGVtLlJlZmxlY3Rpb24uQmluZGluZ0ZsYWdzXSdOb25QdWJsaWMsSW5zdGFuY2UnKQogICAgICAgIGlmICgkZmxkIC1uZSAkbnVsbCkgeyAkZmxkLlNldFZhbHVlKFtTeXN0ZW0uQXBwRG9tYWluXTo6Q3VycmVudERvbWFpbiwgJGV2KSB9CiAgICB9IGNhdGNoIHt9Cn0KRW5hYmxlLUlzb2xhdGVkU3RvcmFnZUV2aWRlbmNlCgpmdW5jdGlvbiBXcml0ZS1MaW5lKFtzdHJpbmddJHRleHQpIHsKICAgIFtDb25zb2xlXTo6T3V0LldyaXRlTGluZSgkdGV4dCkKICAgIFtDb25zb2xlXTo6T3V0LkZsdXNoKCkKfQoKZnVuY3Rpb24gR2V0LUNsZWFuTWVzc2FnZSgkZXJyKSB7CiAgICAkZXggPSAkZXJyCiAgICBpZiAoJGV4IC1pcyBbU3lzdGVtLk1hbmFnZW1lbnQuQXV0b21hdGlvbi5FcnJvclJlY29yZF0pIHsgJGV4ID0gJGV4LkV4Y2VwdGlvbiB9CiAgICB3aGlsZSAoJGV4IC1uZSAkbnVsbCAtYW5kICgkZXggLWlzIFtTeXN0ZW0uTWFuYWdlbWVudC5BdXRvbWF0aW9uLk1ldGhvZEludm9jYXRpb25FeGNlcHRpb25dIC1vciAkZXggLWlzIFtTeXN0ZW0uUmVmbGVjdGlvbi5UYXJnZXRJbnZvY2F0aW9uRXhjZXB0aW9uXSkgLWFuZCAkZXguSW5uZXJFeGNlcHRpb24gLW5lICRudWxsKSB7CiAgICAgICAgJGV4ID0gJGV4LklubmVyRXhjZXB0aW9uCiAgICB9CiAgICAkbXNnID0gJycKICAgIGlmICgkZXggLW5lICRudWxsKSB7ICRtc2cgPSBbc3RyaW5nXSRleC5NZXNzYWdlIH0gZWxzZSB7ICRtc2cgPSBbc3RyaW5nXSRlcnIgfQogICAgJG1zZyA9ICRtc2cgLXJlcGxhY2UgIltgcmBuYHRdKyIsICcgJwogICAgJG1zZyA9ICRtc2cgLXJlcGxhY2UgJ1t8XScsICcvJwogICAgcmV0dXJuICRtc2cuVHJpbSgpCn0KCmZ1bmN0aW9uIEdldC1DbkZyb21DZXJ0KCRjZXJ0LCBbYm9vbF0kaXNzdWVyKSB7CiAgICB0cnkgewogICAgICAgICRuID0gJGNlcnQuR2V0TmFtZUluZm8oW1N5c3RlbS5TZWN1cml0eS5DcnlwdG9ncmFwaHkuWDUwOUNlcnRpZmljYXRlcy5YNTA5TmFtZVR5cGVdOjpTaW1wbGVOYW1lLCAkaXNzdWVyKQogICAgICAgIGlmICgkbikgeyByZXR1cm4gJG4gfQogICAgfSBjYXRjaCB7fQogICAgaWYgKCRpc3N1ZXIpIHsgcmV0dXJuICRjZXJ0Lklzc3VlciB9IGVsc2UgeyByZXR1cm4gJGNlcnQuU3ViamVjdCB9Cn0KCmZ1bmN0aW9uIFRlc3QtQnl0ZXNDb250YWluKFtieXRlW11dJGhheSwgW2J5dGVbXV0kbmVlZGxlKSB7CiAgICBpZiAoJGhheSAtZXEgJG51bGwgLW9yICRuZWVkbGUgLWVxICRudWxsKSB7IHJldHVybiAkZmFsc2UgfQogICAgJG4gPSAkbmVlZGxlLkxlbmd0aAogICAgZm9yICgkaSA9IDA7ICRpIC1sZSAkaGF5Lkxlbmd0aCAtICRuOyAkaSsrKSB7CiAgICAgICAgJG9rID0gJHRydWUKICAgICAgICBmb3IgKCRqID0gMDsgJGogLWx0ICRuOyAkaisrKSB7CiAgICAgICAgICAgIGlmICgkaGF5WyRpICsgJGpdIC1uZSAkbmVlZGxlWyRqXSkgeyAkb2sgPSAkZmFsc2U7IGJyZWFrIH0KICAgICAgICB9CiAgICAgICAgaWYgKCRvaykgeyByZXR1cm4gJHRydWUgfQogICAgfQogICAgcmV0dXJuICRmYWxzZQp9CgpmdW5jdGlvbiBUZXN0LVF1YWxpZmllZCgkY2VydCkgewogICAgIyBRQ1N0YXRlbWVudHMgMS4zLjYuMS41LjUuNy4xLjMgY29tIFFjQ29tcGxpYW5jZSAoMC40LjAuMTg2Mi4xLjEpIGUgUWNTU0NEICgwLjQuMC4xODYyLjEuNCkKICAgICRxY0NvbXBsaWFuY2UgPSBbYnl0ZVtdXSgweDA2LCAweDA2LCAweDA0LCAweDAwLCAweDhFLCAweDQ2LCAweDAxLCAweDAxKQogICAgJHFjU3NjZCA9IFtieXRlW11dKDB4MDYsIDB4MDYsIDB4MDQsIDB4MDAsIDB4OEUsIDB4NDYsIDB4MDEsIDB4MDQpCiAgICBmb3JlYWNoICgkZXh0IGluICRjZXJ0LkV4dGVuc2lvbnMpIHsKICAgICAgICBpZiAoJGV4dC5PaWQgLW5lICRudWxsIC1hbmQgJGV4dC5PaWQuVmFsdWUgLWVxICcxLjMuNi4xLjUuNS43LjEuMycpIHsKICAgICAgICAgICAgJHJhdyA9ICRleHQuUmF3RGF0YQogICAgICAgICAgICBpZiAoKFRlc3QtQnl0ZXNDb250YWluICRyYXcgJHFjQ29tcGxpYW5jZSkgLWFuZCAoVGVzdC1CeXRlc0NvbnRhaW4gJHJhdyAkcWNTc2NkKSkgeyByZXR1cm4gJHRydWUgfQogICAgICAgIH0KICAgIH0KICAgIHJldHVybiAkZmFsc2UKfQoKZnVuY3Rpb24gVGVzdC1Ob25SZXB1ZGlhdGlvbigkY2VydCkgewogICAgZm9yZWFjaCAoJGV4dCBpbiAkY2VydC5FeHRlbnNpb25zKSB7CiAgICAgICAgaWYgKCRleHQgLWlzIFtTeXN0ZW0uU2VjdXJpdHkuQ3J5cHRvZ3JhcGh5Llg1MDlDZXJ0aWZpY2F0ZXMuWDUwOUtleVVzYWdlRXh0ZW5zaW9uXSkgewogICAgICAgICAgICAkbnIgPSBbU3lzdGVtLlNlY3VyaXR5LkNyeXB0b2dyYXBoeS5YNTA5Q2VydGlmaWNhdGVzLlg1MDlLZXlVc2FnZUZsYWdzXTo6Tm9uUmVwdWRpYXRpb24KICAgICAgICAgICAgcmV0dXJuICgoJGV4dC5LZXlVc2FnZXMgLWJhbmQgJG5yKSAtZXEgJG5yKQogICAgICAgIH0KICAgIH0KICAgIHJldHVybiAkZmFsc2UKfQoKZnVuY3Rpb24gSW52b2tlLUxpc3QgewogICAgJG5vdyA9IEdldC1EYXRlCiAgICAkcmVzdWx0ID0gTmV3LU9iamVjdCBTeXN0ZW0uQ29sbGVjdGlvbnMuQXJyYXlMaXN0CiAgICAkc3RvcmUgPSBOZXctT2JqZWN0IFN5c3RlbS5TZWN1cml0eS5DcnlwdG9ncmFwaHkuWDUwOUNlcnRpZmljYXRlcy5YNTA5U3RvcmUoJ015JywgJ0N1cnJlbnRVc2VyJykKICAgICRzdG9yZS5PcGVuKFtTeXN0ZW0uU2VjdXJpdHkuQ3J5cHRvZ3JhcGh5Llg1MDlDZXJ0aWZpY2F0ZXMuT3BlbkZsYWdzXTo6UmVhZE9ubHkpCiAgICB0cnkgewogICAgICAgIGZvcmVhY2ggKCRjIGluICRzdG9yZS5DZXJ0aWZpY2F0ZXMpIHsKICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgIGlmICgtbm90ICRjLkhhc1ByaXZhdGVLZXkpIHsgY29udGludWUgfQogICAgICAgICAgICAgICAgaWYgKCRjLk5vdEJlZm9yZSAtZ3QgJG5vdyAtb3IgJGMuTm90QWZ0ZXIgLWx0ICRub3cpIHsgY29udGludWUgfQogICAgICAgICAgICAgICAgaWYgKC1ub3QgKFRlc3QtTm9uUmVwdWRpYXRpb24gJGMpKSB7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICRpdGVtID0gW29yZGVyZWRdQHsKICAgICAgICAgICAgICAgICAgICB0aHVtYnByaW50ID0gW3N0cmluZ10kYy5UaHVtYnByaW50CiAgICAgICAgICAgICAgICAgICAgY24gICAgICAgICA9IFtzdHJpbmddKEdldC1DbkZyb21DZXJ0ICRjICRmYWxzZSkKICAgICAgICAgICAgICAgICAgICBpc3N1ZXIgICAgID0gW3N0cmluZ10oR2V0LUNuRnJvbUNlcnQgJGMgJHRydWUpCiAgICAgICAgICAgICAgICAgICAgbm90QWZ0ZXIgICA9ICRjLk5vdEFmdGVyLlRvU3RyaW5nKCd5eXl5LU1NLWRkJywgW1N5c3RlbS5HbG9iYWxpemF0aW9uLkN1bHR1cmVJbmZvXTo6SW52YXJpYW50Q3VsdHVyZSkKICAgICAgICAgICAgICAgICAgICBxdWFsaWZpZWQgID0gW2Jvb2xdKFRlc3QtUXVhbGlmaWVkICRjKQogICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgW3ZvaWRdJHJlc3VsdC5BZGQoKE5ldy1PYmplY3QgUFNPYmplY3QgLVByb3BlcnR5ICRpdGVtKSkKICAgICAgICAgICAgfSBjYXRjaCB7fQogICAgICAgIH0KICAgIH0gZmluYWxseSB7CiAgICAgICAgJHN0b3JlLkNsb3NlKCkKICAgIH0KICAgICRqc29uID0gQ29udmVydFRvLUpzb24gLUlucHV0T2JqZWN0IEAoJHJlc3VsdC5Ub0FycmF5KCkpIC1Db21wcmVzcyAtRGVwdGggMwogICAgaWYgKFtzdHJpbmddOjpJc051bGxPckVtcHR5KCRqc29uKSkgeyAkanNvbiA9ICdbXScgfQogICAgV3JpdGUtTGluZSAkanNvbgogICAgZXhpdCAwCn0KCmZ1bmN0aW9uIEdldC1TaWduaW5nQ2VydCB7CiAgICBpZiAoJFBmeCAtbmUgJycpIHsKICAgICAgICBpZiAoLW5vdCBbU3lzdGVtLklPLkZpbGVdOjpFeGlzdHMoJFBmeCkpIHsgdGhyb3cgKCdGaWNoZWlybyBQRlggbmFvIGVuY29udHJhZG86ICcgKyAkUGZ4KSB9CiAgICAgICAgJHB3ID0gW0Vudmlyb25tZW50XTo6R2V0RW52aXJvbm1lbnRWYXJpYWJsZSgnRFdGWF9QRlhfUFcnKQogICAgICAgIGlmICgkcHcgLWVxICRudWxsKSB7ICRwdyA9ICcnIH0KICAgICAgICAkZmxhZ3MgPSBbU3lzdGVtLlNlY3VyaXR5LkNyeXB0b2dyYXBoeS5YNTA5Q2VydGlmaWNhdGVzLlg1MDlLZXlTdG9yYWdlRmxhZ3NdOjpVc2VyS2V5U2V0CiAgICAgICAgJGNlcnQgPSBOZXctT2JqZWN0IFN5c3RlbS5TZWN1cml0eS5DcnlwdG9ncmFwaHkuWDUwOUNlcnRpZmljYXRlcy5YNTA5Q2VydGlmaWNhdGUyKCRQZngsICRwdywgJGZsYWdzKQogICAgICAgIGlmICgtbm90ICRjZXJ0Lkhhc1ByaXZhdGVLZXkpIHsgdGhyb3cgJ08gUEZYIG5hbyBjb250ZW0gY2hhdmUgcHJpdmFkYScgfQogICAgICAgIHJldHVybiAkY2VydAogICAgfQogICAgaWYgKCRUaHVtYnByaW50IC1uZSAnJykgewogICAgICAgICR0cCA9ICgkVGh1bWJwcmludCAtcmVwbGFjZSAnW14wLTlBLUZhLWZdJywgJycpLlRvVXBwZXJJbnZhcmlhbnQoKQogICAgICAgIGlmICgkdHAgLWVxICcnKSB7IHRocm93ICdUaHVtYnByaW50IGludmFsaWRvJyB9CiAgICAgICAgJHN0b3JlID0gTmV3LU9iamVjdCBTeXN0ZW0uU2VjdXJpdHkuQ3J5cHRvZ3JhcGh5Llg1MDlDZXJ0aWZpY2F0ZXMuWDUwOVN0b3JlKCdNeScsICdDdXJyZW50VXNlcicpCiAgICAgICAgJHN0b3JlLk9wZW4oW1N5c3RlbS5TZWN1cml0eS5DcnlwdG9ncmFwaHkuWDUwOUNlcnRpZmljYXRlcy5PcGVuRmxhZ3NdOjpSZWFkT25seSkKICAgICAgICB0cnkgewogICAgICAgICAgICBmb3JlYWNoICgkYyBpbiAkc3RvcmUuQ2VydGlmaWNhdGVzKSB7CiAgICAgICAgICAgICAgICBpZiAoKFtzdHJpbmddJGMuVGh1bWJwcmludCkuVG9VcHBlckludmFyaWFudCgpIC1lcSAkdHApIHsKICAgICAgICAgICAgICAgICAgICBpZiAoLW5vdCAkYy5IYXNQcml2YXRlS2V5KSB7IHRocm93ICdPIGNlcnRpZmljYWRvIG5hbyB0ZW0gY2hhdmUgcHJpdmFkYSBhc3NvY2lhZGEnIH0KICAgICAgICAgICAgICAgICAgICByZXR1cm4gJGMKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgIH0gZmluYWxseSB7CiAgICAgICAgICAgICRzdG9yZS5DbG9zZSgpCiAgICAgICAgfQogICAgICAgIHRocm93ICgnQ2VydGlmaWNhZG8gbmFvIGVuY29udHJhZG8gbm8gcmVwb3NpdG9yaW8gcGVzc29hbDogJyArICR0cCkKICAgIH0KICAgIHRocm93ICdJbmRpcXVlIC1UaHVtYnByaW50IG91IC1QZngnCn0KCmZ1bmN0aW9uIEdldC1IYXNoVXJpKFtzdHJpbmddJGgpIHsKICAgIHN3aXRjaCAoJGguVG9Mb3dlckludmFyaWFudCgpKSB7CiAgICAgICAgJ3NoYTEnIHsgcmV0dXJuICdodHRwOi8vd3d3LnczLm9yZy8yMDAwLzA5L3htbGRzaWcjc2hhMScgfQogICAgICAgICdzaGEyNTYnIHsgcmV0dXJuICdodHRwOi8vd3d3LnczLm9yZy8yMDAxLzA0L3htbGVuYyNzaGEyNTYnIH0KICAgICAgICBkZWZhdWx0IHsgdGhyb3cgKCdBbGdvcml0bW8gZGUgaGFzaCBpbnZhbGlkbzogJyArICRoICsgJyAodXNlIHNoYTEgb3Ugc2hhMjU2KScpIH0KICAgIH0KfQoKZnVuY3Rpb24gSW52b2tlLVNpZ25PbmUoW3N0cmluZ10kaW5QYXRoLCBbc3RyaW5nXSRvdXRQYXRoLCAkY2VydCwgW3N0cmluZ10kaGFzaFVyaSkgewogICAgJGluRnVsbCA9IFtTeXN0ZW0uSU8uUGF0aF06OkdldEZ1bGxQYXRoKCRpblBhdGgpCiAgICAkb3V0RnVsbCA9IFtTeXN0ZW0uSU8uUGF0aF06OkdldEZ1bGxQYXRoKCRvdXRQYXRoKQogICAgaWYgKC1ub3QgW1N5c3RlbS5JTy5GaWxlXTo6RXhpc3RzKCRpbkZ1bGwpKSB7IHRocm93ICgnRmljaGVpcm8gZGUgZW50cmFkYSBuYW8gZW5jb250cmFkbzogJyArICRpbkZ1bGwpIH0KICAgICRpblBsYWNlID0gW3N0cmluZ106OkVxdWFscygkaW5GdWxsLCAkb3V0RnVsbCwgW1N5c3RlbS5TdHJpbmdDb21wYXJpc29uXTo6T3JkaW5hbElnbm9yZUNhc2UpCiAgICAkY29waWVkID0gJGZhbHNlCiAgICAkb2sgPSAkZmFsc2UKICAgICRwa2cgPSAkbnVsbAogICAgdHJ5IHsKICAgICAgICBpZiAoLW5vdCAkaW5QbGFjZSkgewogICAgICAgICAgICAkZGlyID0gW1N5c3RlbS5JTy5QYXRoXTo6R2V0RGlyZWN0b3J5TmFtZSgkb3V0RnVsbCkKICAgICAgICAgICAgaWYgKCRkaXIgLWFuZCAtbm90IFtTeXN0ZW0uSU8uRGlyZWN0b3J5XTo6RXhpc3RzKCRkaXIpKSB7IFt2b2lkXVtTeXN0ZW0uSU8uRGlyZWN0b3J5XTo6Q3JlYXRlRGlyZWN0b3J5KCRkaXIpIH0KICAgICAgICAgICAgW1N5c3RlbS5JTy5GaWxlXTo6Q29weSgkaW5GdWxsLCAkb3V0RnVsbCwgJHRydWUpCiAgICAgICAgICAgICRjb3BpZWQgPSAkdHJ1ZQogICAgICAgICAgICAkYXR0ciA9IFtTeXN0ZW0uSU8uRmlsZV06OkdldEF0dHJpYnV0ZXMoJG91dEZ1bGwpCiAgICAgICAgICAgIGlmICgoJGF0dHIgLWJhbmQgW1N5c3RlbS5JTy5GaWxlQXR0cmlidXRlc106OlJlYWRPbmx5KSAtbmUgMCkgewogICAgICAgICAgICAgICAgW1N5c3RlbS5JTy5GaWxlXTo6U2V0QXR0cmlidXRlcygkb3V0RnVsbCwgKCRhdHRyIC1iYW5kICgtYm5vdCBbU3lzdGVtLklPLkZpbGVBdHRyaWJ1dGVzXTo6UmVhZE9ubHkpKSkKICAgICAgICAgICAgfQogICAgICAgIH0KICAgICAgICAkcGtnID0gW1N5c3RlbS5JTy5QYWNrYWdpbmcuUGFja2FnZV06Ok9wZW4oJG91dEZ1bGwsIFtTeXN0ZW0uSU8uRmlsZU1vZGVdOjpPcGVuLCBbU3lzdGVtLklPLkZpbGVBY2Nlc3NdOjpSZWFkV3JpdGUsIFtTeXN0ZW0uSU8uRmlsZVNoYXJlXTo6Tm9uZSkKICAgICAgICAkZHNtID0gTmV3LU9iamVjdCBTeXN0ZW0uSU8uUGFja2FnaW5nLlBhY2thZ2VEaWdpdGFsU2lnbmF0dXJlTWFuYWdlcigkcGtnKQogICAgICAgIGlmICgkZHNtLklzU2lnbmVkKSB7ICRkc20uUmVtb3ZlQWxsU2lnbmF0dXJlcygpIH0KICAgICAgICAkZHNtLkNlcnRpZmljYXRlT3B0aW9uID0gW1N5c3RlbS5JTy5QYWNrYWdpbmcuQ2VydGlmaWNhdGVFbWJlZGRpbmdPcHRpb25dOjpJbkNlcnRpZmljYXRlUGFydAogICAgICAgICRkc20uSGFzaEFsZ29yaXRobSA9ICRoYXNoVXJpCiAgICAgICAgJHBhcnRzID0gTmV3LU9iamVjdCAnU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuTGlzdFtTeXN0ZW0uVXJpXScKICAgICAgICBmb3JlYWNoICgkcCBpbiBAKCRwa2cuR2V0UGFydHMoKSkpIHsKICAgICAgICAgICAgJHUgPSAkcC5VcmkuT3JpZ2luYWxTdHJpbmcKICAgICAgICAgICAgaWYgKCR1LlN0YXJ0c1dpdGgoJFNpZ1NlcnZpY2VzUHJlZml4LCBbU3lzdGVtLlN0cmluZ0NvbXBhcmlzb25dOjpPcmRpbmFsSWdub3JlQ2FzZSkpIHsgY29udGludWUgfQogICAgICAgICAgICAkcGFydHMuQWRkKCRwLlVyaSkKICAgICAgICB9CiAgICAgICAgaWYgKCRwYXJ0cy5Db3VudCAtZXEgMCkgeyB0aHJvdyAnTyBwYWNvdGUgbmFvIGNvbnRlbSBwYXJ0ZXMgcGFyYSBhc3NpbmFyJyB9CiAgICAgICAgW3ZvaWRdJGRzbS5TaWduKCRwYXJ0cywgJGNlcnQpCiAgICAgICAgJHBrZy5DbG9zZSgpCiAgICAgICAgJHBrZyA9ICRudWxsCiAgICAgICAgJG9rID0gJHRydWUKICAgIH0gZmluYWxseSB7CiAgICAgICAgaWYgKCRwa2cgLW5lICRudWxsKSB7IHRyeSB7ICRwa2cuQ2xvc2UoKSB9IGNhdGNoIHt9IH0KICAgICAgICBpZiAoLW5vdCAkb2sgLWFuZCAkY29waWVkKSB7IHRyeSB7IFtTeXN0ZW0uSU8uRmlsZV06OkRlbGV0ZSgkb3V0RnVsbCkgfSBjYXRjaCB7fSB9CiAgICB9CiAgICByZXR1cm4gJG91dEZ1bGwKfQoKZnVuY3Rpb24gSW52b2tlLVNpZ24gewogICAgaWYgKCRMaXN0RmlsZSAtZXEgJycpIHsgV3JpdGUtTGluZSAnRkFMSEF8RmFsdGEgbyBwYXJhbWV0cm8gLUxpc3RGaWxlJzsgZXhpdCAxIH0KICAgIGlmICgtbm90IFtTeXN0ZW0uSU8uRmlsZV06OkV4aXN0cygkTGlzdEZpbGUpKSB7IFdyaXRlLUxpbmUgKCdGQUxIQXxMaXN0YSBkZSB0cmFiYWxob3MgbmFvIGVuY29udHJhZGE6ICcgKyAkTGlzdEZpbGUpOyBleGl0IDEgfQogICAgdHJ5IHsKICAgICAgICAkaGFzaFVyaSA9IEdldC1IYXNoVXJpICRIYXNoCiAgICB9IGNhdGNoIHsKICAgICAgICBXcml0ZS1MaW5lICgnRkFMSEF8JyArIChHZXQtQ2xlYW5NZXNzYWdlICRfKSk7IGV4aXQgMQogICAgfQogICAgdHJ5IHsKICAgICAgICAkbGluZXMgPSBbU3lzdGVtLklPLkZpbGVdOjpSZWFkQWxsTGluZXMoJExpc3RGaWxlLCAoTmV3LU9iamVjdCBTeXN0ZW0uVGV4dC5VVEY4RW5jb2RpbmcgJGZhbHNlKSkKICAgIH0gY2F0Y2ggewogICAgICAgIFdyaXRlLUxpbmUgKCdGQUxIQXxFcnJvIGFvIGxlciBhIGxpc3RhIGRlIHRyYWJhbGhvczogJyArIChHZXQtQ2xlYW5NZXNzYWdlICRfKSk7IGV4aXQgMQogICAgfQogICAgdHJ5IHsKICAgICAgICAkY2VydCA9IEdldC1TaWduaW5nQ2VydAogICAgfSBjYXRjaCB7CiAgICAgICAgV3JpdGUtTGluZSAoJ0ZBTEhBfEVycm8gYW8gY2FycmVnYXIgbyBjZXJ0aWZpY2FkbzogJyArIChHZXQtQ2xlYW5NZXNzYWdlICRfKSk7IGV4aXQgMQogICAgfQogICAgJGZhaWxlZCA9IDAKICAgIGZvcmVhY2ggKCRyYXcgaW4gJGxpbmVzKSB7CiAgICAgICAgJGxpbmUgPSAoW3N0cmluZ10kcmF3KS5UcmltKFtjaGFyXTB4RkVGRiwgJyAnLCAiYHQiLCAiYHIiLCAiYG4iKQogICAgICAgIGlmICgkbGluZSAtZXEgJycpIHsgY29udGludWUgfQogICAgICAgICRmaWVsZHMgPSAkbGluZS5TcGxpdChbY2hhcl0nfCcpCiAgICAgICAgaWYgKCRmaWVsZHMuTGVuZ3RoIC1uZSAyIC1vciAkZmllbGRzWzBdLlRyaW0oKSAtZXEgJycgLW9yICRmaWVsZHNbMV0uVHJpbSgpIC1lcSAnJykgewogICAgICAgICAgICAkZmFpbGVkKysKICAgICAgICAgICAgV3JpdGUtTGluZSAoJ0VSUk98JyArICRsaW5lICsgJ3xMaW5oYSBpbnZhbGlkYSAoZXNwZXJhZG8gZW50cmFkYXxzYWlkYSknKQogICAgICAgICAgICBjb250aW51ZQogICAgICAgIH0KICAgICAgICAkaW5QYXRoID0gJGZpZWxkc1swXS5UcmltKCkuVHJpbSgnIicpCiAgICAgICAgJG91dFBhdGggPSAkZmllbGRzWzFdLlRyaW0oKS5UcmltKCciJykKICAgICAgICB0cnkgewogICAgICAgICAgICAkZG9uZSA9IEludm9rZS1TaWduT25lICRpblBhdGggJG91dFBhdGggJGNlcnQgJGhhc2hVcmkKICAgICAgICAgICAgV3JpdGUtTGluZSAoJ09LfCcgKyAkb3V0UGF0aCkKICAgICAgICB9IGNhdGNoIHsKICAgICAgICAgICAgJGZhaWxlZCsrCiAgICAgICAgICAgIFdyaXRlLUxpbmUgKCdFUlJPfCcgKyAkaW5QYXRoICsgJ3wnICsgKEdldC1DbGVhbk1lc3NhZ2UgJF8pKQogICAgICAgIH0KICAgIH0KICAgIGlmICgkZmFpbGVkIC1ndCAwKSB7IGV4aXQgMiB9CiAgICBleGl0IDAKfQoKZnVuY3Rpb24gSW52b2tlLVZlcmlmeSB7CiAgICBpZiAoJEluIC1lcSAnJykgeyBXcml0ZS1MaW5lICdGQUxIQXxGYWx0YSBvIHBhcmFtZXRybyAtSW4nOyBleGl0IDEgfQogICAgJHBrZyA9ICRudWxsCiAgICB0cnkgewogICAgICAgICRmdWxsID0gW1N5c3RlbS5JTy5QYXRoXTo6R2V0RnVsbFBhdGgoJEluKQogICAgICAgIGlmICgtbm90IFtTeXN0ZW0uSU8uRmlsZV06OkV4aXN0cygkZnVsbCkpIHsgdGhyb3cgKCdGaWNoZWlybyBuYW8gZW5jb250cmFkbzogJyArICRmdWxsKSB9CiAgICAgICAgJHBrZyA9IFtTeXN0ZW0uSU8uUGFja2FnaW5nLlBhY2thZ2VdOjpPcGVuKCRmdWxsLCBbU3lzdGVtLklPLkZpbGVNb2RlXTo6T3BlbiwgW1N5c3RlbS5JTy5GaWxlQWNjZXNzXTo6UmVhZCwgW1N5c3RlbS5JTy5GaWxlU2hhcmVdOjpSZWFkKQogICAgICAgICRkc20gPSBOZXctT2JqZWN0IFN5c3RlbS5JTy5QYWNrYWdpbmcuUGFja2FnZURpZ2l0YWxTaWduYXR1cmVNYW5hZ2VyKCRwa2cpCiAgICAgICAgJGNvdW50ID0gJGRzbS5TaWduYXR1cmVzLkNvdW50CiAgICAgICAgJHZhbGlkID0gJGZhbHNlCiAgICAgICAgJG5hbWVzID0gTmV3LU9iamVjdCBTeXN0ZW0uQ29sbGVjdGlvbnMuQXJyYXlMaXN0CiAgICAgICAgaWYgKCRjb3VudCAtZ3QgMCkgewogICAgICAgICAgICAkcmVzID0gJGRzbS5WZXJpZnlTaWduYXR1cmVzKCRmYWxzZSkKICAgICAgICAgICAgJHZhbGlkID0gKCRyZXMgLWVxIFtTeXN0ZW0uSU8uUGFja2FnaW5nLlZlcmlmeVJlc3VsdF06OlN1Y2Nlc3MpCiAgICAgICAgICAgIGZvcmVhY2ggKCRzIGluICRkc20uU2lnbmF0dXJlcykgewogICAgICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICAgICBpZiAoJHMuU2lnbmVyIC1uZSAkbnVsbCkgewogICAgICAgICAgICAgICAgICAgICAgICAkYzIgPSBOZXctT2JqZWN0IFN5c3RlbS5TZWN1cml0eS5DcnlwdG9ncmFwaHkuWDUwOUNlcnRpZmljYXRlcy5YNTA5Q2VydGlmaWNhdGUyKCRzLlNpZ25lcikKICAgICAgICAgICAgICAgICAgICAgICAgJGNuID0gW3N0cmluZ10oR2V0LUNuRnJvbUNlcnQgJGMyICRmYWxzZSkKICAgICAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgJG5hbWVzLkNvbnRhaW5zKCRjbikpIHsgW3ZvaWRdJG5hbWVzLkFkZCgkY24pIH0KICAgICAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICB9IGNhdGNoIHt9CiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICAgICAgJHNpZ25lciA9ICgoJG5hbWVzLlRvQXJyYXkoKSkgLWpvaW4gJzsgJykgLXJlcGxhY2UgIltgcmBufF0iLCAnICcKICAgICAgICBXcml0ZS1MaW5lICgnU0lHU3wnICsgJGNvdW50ICsgJ3wnICsgKCQoaWYgKCR2YWxpZCkgeyAndHJ1ZScgfSBlbHNlIHsgJ2ZhbHNlJyB9KSkgKyAnfCcgKyAkc2lnbmVyKQogICAgICAgICRwa2cuQ2xvc2UoKQogICAgICAgICRwa2cgPSAkbnVsbAogICAgICAgIGV4aXQgMAogICAgfSBjYXRjaCB7CiAgICAgICAgV3JpdGUtTGluZSAoJ0ZBTEhBfCcgKyAkSW4gKyAnfCcgKyAoR2V0LUNsZWFuTWVzc2FnZSAkXykpCiAgICAgICAgZXhpdCAxCiAgICB9IGZpbmFsbHkgewogICAgICAgIGlmICgkcGtnIC1uZSAkbnVsbCkgeyB0cnkgeyAkcGtnLkNsb3NlKCkgfSBjYXRjaCB7fSB9CiAgICB9Cn0KCnN3aXRjaCAoJE1vZGUuVG9Mb3dlckludmFyaWFudCgpKSB7CiAgICAnbGlzdCcgeyBJbnZva2UtTGlzdCB9CiAgICAnc2lnbicgeyBJbnZva2UtU2lnbiB9CiAgICAndmVyaWZ5JyB7IEludm9rZS1WZXJpZnkgfQogICAgZGVmYXVsdCB7CiAgICAgICAgV3JpdGUtTGluZSAnRkFMSEF8TW9kbyBpbnZhbGlkby4gVXNlIC1Nb2RlIGxpc3QsIHNpZ24gb3UgdmVyaWZ5JwogICAgICAgIGV4aXQgMQogICAgfQp9Cg=="
DWFX_HASH = "sha1"
_PDFTOTEXT = []

def pdftotext_exe():
    if not _PDFTOTEXT:
        try:
            _PDFTOTEXT.append(encontrar_pdftotext(os.environ.get("FERR_BAT_DIR") or None))
        except Exception:
            _PDFTOTEXT.append(None)
    return _PDFTOTEXT[0]

def _ps_correr(args, env_extra=None, ao_ler=None):
    """Corre o ajudante PowerShell; devolve (codigo, linhas). ao_ler(linha) em tempo real."""
    ps1 = os.path.join(tempfile.gettempdir(), "dwfx_sign_%s.ps1" % uuid.uuid4().hex)
    with open(ps1, "wb") as f:
        f.write(base64.b64decode(DWFX_PS_B64))
    env = dict(os.environ)
    if env_extra:
        env.update(env_extra)
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps1] + list(args)
    linhas = []
    try:
        proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, env=env)
        for raw in proc.stdout:
            try:
                linha = raw.decode("utf-8")
            except UnicodeDecodeError:
                linha = raw.decode("mbcs" if os.name == "nt" else "latin-1", "replace")
            linha = linha.rstrip("\r\n")
            linhas.append(linha)
            if ao_ler:
                ao_ler(linha)
        proc.wait()
        return proc.returncode, linhas
    finally:
        try: os.remove(ps1)
        except Exception: pass

def dwfx_listar_certs():
    """Certificados do Windows (utilizador) com chave privada e uso de assinatura."""
    try:
        cod, linhas = _ps_correr(["-Mode", "list"])
    except Exception as e:
        print("  [ERRO] Nao consegui consultar os certificados do Windows:", e)
        return []
    txt = "\n".join(l for l in linhas if l.strip())
    i = txt.find("[")
    if i < 0:
        return []
    try:
        v = json.loads(txt[i:])
    except Exception:
        return []
    if isinstance(v, dict):
        v = [v]
    return [c for c in v if c and c.get("thumbprint")]

def _fmt_cert(c):
    q = "  <== QUALIFICADO" if c.get("qualified") else ""
    return "%s  |  emitido por %s  |  valido ate %s  |  %s...%s" % (
        c.get("cn", "?"), c.get("issuer", "?"), c.get("notAfter", "?"),
        c["thumbprint"][:6], q)

def escolher_cert_windows(certs):
    """Escolha EXPLICITA (nunca automatica): ha certificados de varias pessoas no PC."""
    if not certs:
        print("  [ERRO] Nenhum certificado de assinatura encontrado no Windows.")
        print("         Cartao de Cidadao: insere o cartao e confirma que a Autenticacao.gov")
        print("         esta instalada (regista os certificados no Windows).")
        return None
    print("  Certificados de ASSINATURA no Windows:")
    for i, c in enumerate(certs, 1):
        print("     [%d] %s" % (i, _fmt_cert(c)))
    print("     [0] nao assinar os DWFx")
    while True:
        r = input("  Escolhe o numero do certificado: ").strip()
        if r == "0":
            return None
        if r.isdigit() and 1 <= int(r) <= len(certs):
            c = certs[int(r) - 1]
            print("  Escolhido:", c.get("cn"), "(ate %s)" % c.get("notAfter"))
            return c
        print("  Valor invalido.")

def dwfx_preparar_assinatura(cfg):
    """Devolve (args, env) para o ajudante, ou None. Usa o MESMO certificado dos PDF."""
    if "dwfx_args" in cfg:
        return cfg["dwfx_args"]
    cfg["dwfx_args"] = None
    if os.name != "nt":
        print("  [!] A assinatura de DWFx so funciona no Windows.")
        return None
    if cfg.get("pfx_path"):
        cfg["dwfx_args"] = (["-Pfx", cfg["pfx_path"]], {"DWFX_PFX_PW": cfg.get("pfx_pw") or ""})
        return cfg["dwfx_args"]
    certs = dwfx_listar_certs()
    tp = None
    tp = cfg.get("signer_tp")
    try:
        if not tp and cfg.get("signer") is not None:
            tp = hashlib.sha1(cfg["signer"].signing_cert.dump()).hexdigest().upper()
    except Exception:
        tp = None
    if tp:
        igual = [c for c in certs if c["thumbprint"].replace(" ", "").upper() == tp]
        if igual:
            print("  DWFx: vou usar o mesmo certificado dos PDF, via Windows:")
            print("        " + _fmt_cert(igual[0]))
            cfg["dwfx_args"] = (["-Thumbprint", tp], None)
            return cfg["dwfx_args"]
        print("  [!] O certificado usado nos PDF nao aparece nos certificados do Windows.")
        print("      (Autenticacao.gov instalada? cartao inserido?) Escolhe outro ou 0.")
    c = escolher_cert_windows(certs)
    if not c:
        return None
    cfg["dwfx_args"] = (["-Thumbprint", c["thumbprint"]], None)
    return cfg["dwfx_args"]

def build_signer_dwfx_only():
    """So ha DWFx no alvo: escolher certificado do Windows ou .pfx, sem abrir o PKCS#11."""
    import getpass
    print()
    print("So ha DWFx para assinar. Com que certificado?")
    print("   [1] Certificado do Windows (Cartao de Cidadao / token)  -> recomendado")
    print("   [2] Ficheiro .pfx / .p12")
    op = input("Opcao (1/2): ").strip()
    cfg = {"p11": None, "signer": None, "reason": None, "location": None, "tsa": None}
    if op == "2":
        pfx = input("  Caminho do certificado .pfx/.p12: ").strip().strip('"')
        if not os.path.isfile(pfx):
            print("  [ERRO] Certificado nao encontrado:", pfx); return None
        cfg["pfx_path"] = pfx
        cfg["pfx_pw"] = getpass.getpass("  Palavra-passe do certificado (nao aparece no ecra): ")
        cfg["dwfx_args"] = (["-Pfx", pfx], {"DWFX_PFX_PW": cfg["pfx_pw"]})
        return cfg
    c = escolher_cert_windows(dwfx_listar_certs())
    if not c:
        return None
    cfg["dwfx_args"] = (["-Thumbprint", c["thumbprint"]], None)
    return cfg

def _listar(t, exts):
    if os.path.isfile(t):
        return [t] if t.lower().endswith(exts) else []
    out = []
    for dp, dn, fns in os.walk(t):
        dn[:] = [d for d in dn if not d.startswith("_ORIGINAIS_")]
        for fn in sorted(fns):
            if fn.lower().endswith(exts):
                out.append(os.path.join(dp, fn))
    return out

def _contar(targets, exts):
    n = 0
    for t in targets:
        n += len(_listar(os.path.abspath(t), exts))
    return n

def substituir_de_local(src, tmp_local, folder_root, backup_root):
    """Guarda o original em backup e poe o novo no lugar (seguro em pastas de rede)."""
    rel = os.path.relpath(src, folder_root)
    bkp = os.path.join(backup_root, rel)
    os.makedirs(os.path.dirname(bkp), exist_ok=True)
    shutil.copy2(src, bkp)
    ao_lado = src + TMP_SIGN
    try:
        shutil.copyfile(tmp_local, ao_lado)
        os.replace(ao_lado, src)
    except Exception:
        try: os.remove(ao_lado)
        except OSError: pass
        raise

def _folhas_mau(info):
    return [f for f in info["folhas"] if f["unidades_unknown"] or f["precisao_auto"]]

def assinar_dwfx_lote(lista, cfg, folder_root, backup_root, stats, falhas):
    """Assina uma lista de DWFx numa so chamada ao Windows (certificado carregado 1 vez)."""
    if not lista:
        return
    pend = []
    tmpd = tempfile.mkdtemp(prefix="dwfx_")
    try:
        for src in lista:
            rel = os.path.relpath(src, folder_root)
            stats["total"] += 1
            try:
                info = dwfx_folhas(src)
            except Exception as e:
                stats["erros"] += 1; falhas.append((rel, "DWFx ilegivel: " + str(e)[:100]))
                print("  [ERRO ler   ]", rel); continue
            if info["assinado"]:
                stats["ja"] += 1
                print("  [ja assinado]", rel + ("  (aviso: tem folhas com unidades por corrigir)" if _folhas_mau(info) else ""))
                continue
            mau = _folhas_mau(info)
            local_in = os.path.join(tmpd, uuid.uuid4().hex + "_in.dwfx")
            local_out = os.path.join(tmpd, uuid.uuid4().hex + "_out.dwfx")
            try:
                shutil.copyfile(src, local_in)
            except Exception as e:
                stats["erros"] += 1; falhas.append((rel, "copia falhou: " + str(e)[:100]))
                print("  [ERRO copia ]", rel); continue
            try:
                with open(src, "r+b"):
                    pass
            except OSError:
                stats["erros"] += 1; falhas.append((rel, "ficheiro aberto noutro programa ou so de leitura"))
                print("  [ERRO aberto]", rel, "-> fecha-o (Design Review?) e repete"); continue
            corr = 0
            if mau and cfg.get("dwfx_corrigir"):
                try:
                    corr = dwfx_reparar(local_in)["folhas"]
                except Exception:
                    corr = 0
                if not corr:
                    stats["erros"] += 1; falhas.append((rel, "correcao de unidades falhou - NAO assinado"))
                    print("  [ERRO corrig]", rel, "-> correcao falhou; nao assinei"); continue
            elif mau:
                print("  [aviso      ]", rel, "-> %d folha(s) com unidades/precisao por corrigir" % len(mau))
            pend.append((src, local_in, local_out, rel, corr))
        if not pend:
            return
        prep = dwfx_preparar_assinatura(cfg)
        if not prep:
            for p in pend:
                falhas.append((p[3], "DWFx nao assinado (sem certificado)"))
                stats["erros"] += 1
            return
        args, env_extra = prep
        if "-Thumbprint" in args:
            print("  (%d DWFx) Com o Cartao de Cidadao o Windows pede o PIN de ASSINATURA" % len(pend))
            print("  em cada ficheiro - e o requisito da assinatura qualificada.")
        listf = os.path.join(tmpd, "jobs.txt")
        with open(listf, "w", encoding="utf-8") as fh:
            for p in pend:
                fh.write(p[1] + "|" + p[2] + "\n")
        por_out = dict((os.path.normcase(p[2]), p) for p in pend)
        por_in = dict((os.path.normcase(p[1]), p) for p in pend)
        feitos = set()

        def ao_ler(linha):
            partes = linha.split("|", 2)
            job = None
            if partes[0] == "OK" and len(partes) >= 2:
                job = por_out.get(os.path.normcase(partes[1].strip()))
            elif partes[0] == "ERRO" and len(partes) >= 2:
                job = por_in.get(os.path.normcase(partes[1].strip()))
            if job is None:
                if linha.strip():
                    print("      " + linha)
                return
            if job[3] in feitos:
                return
            feitos.add(job[3])
            src, li, lo, rel, corr = job
            if partes[0] == "OK" and not os.path.isfile(lo):
                partes = ["ERRO", li, "o ajudante nao criou o ficheiro assinado"]
            if partes[0] == "ERRO":
                msg = partes[-1]
                stats["erros"] += 1; falhas.append((rel, "assinatura DWFx falhou: " + msg[:150]))
                print("  [ERRO assin ]", rel, "->", msg[:90]); return
            try:
                substituir_de_local(src, lo, folder_root, backup_root)
            except Exception as e:
                stats["erros"] += 1; falhas.append((rel, "falha gravar (aberto no Design Review?): " + str(e)))
                print("  [ERRO gravar]", rel, "->", e); return
            stats["ok"] += 1; stats["sig"] += 1
            print("  [ASSINADO   ]", rel, "-> DWFx" + ((" (+%d folha(s) corrigidas)" % corr) if corr else ""))

        extra = ["-Mode", "sign"] + list(args) + ["-ListFile", listf]
        if DWFX_HASH and not DWFX_HASH.startswith("@@"):
            extra += ["-Hash", DWFX_HASH]
        try:
            cod, _l = _ps_correr(extra, env_extra, ao_ler)
        except Exception as e:
            cod = -1
            print("  [ERRO] Nao consegui correr o ajudante de assinatura do Windows:", e)
        if cod == 1:
            if "-Pfx" in args:
                print("  [ERRO] Nao consegui abrir o .pfx (palavra-passe errada?).")
            else:
                print("  [ERRO] O certificado nao pode ser usado pelo Windows (cartao inserido? PIN?).")
        for p in pend:
            if p[3] not in feitos:
                stats["erros"] += 1; falhas.append((p[3], "DWFx nao assinado (ajudante parou)"))
    finally:
        shutil.rmtree(tmpd, ignore_errors=True)

def corrigir_dwfx(targets, perguntar=True):
    """Corrige unidades (metros) e precisao (0.00) nas folhas DWFx, com backup."""
    ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    tot = ok = erros = 0; sem_assin = []
    print("Operacao: Corrigir DWFx (unidades metros / precisao 0.00)")
    for target in targets:
        t = os.path.abspath(target)
        base = t if os.path.isdir(t) else os.path.dirname(t)
        backup_root = os.path.join(base, "_ORIGINAIS_ANTES_CORRIGIR_DWFX_" + ts)
        lista = []
        for src in _listar(t, (".dwfx",)):
            try:
                info = dwfx_folhas(src)
            except Exception:
                print("  [ERRO ler   ]", os.path.relpath(src, base)); erros += 1; continue
            mau = _folhas_mau(info)
            if mau:
                lista.append((src, info, mau))
        print("-" * 64); print("Pasta:", t)
        if not lista:
            print("  Nenhum DWFx com folhas a corrigir."); continue
        modo = "T"
        if perguntar:
            for src, info, mau in lista:
                print("   - %s : %d folha(s)%s" % (os.path.relpath(src, base), len(mau),
                      "  [assinado -> a assinatura sera removida]" if info["assinado"] else ""))
            while True:
                modo = input("  Corrigir [T]odos, [U]m a um, ou [N]enhum? [T]: ").strip().upper() or "T"
                if modo in ("T", "U", "N"):
                    break
                print("  Responde T, U ou N.")
            if modo.startswith("N"):
                print("  Nada alterado."); continue
        ok_antes = ok
        for src, info, mau in lista:
            rel = os.path.relpath(src, base); tot += 1
            if modo.startswith("U"):
                if input("  Corrigir '%s'? (S/N): " % rel).strip().lower() != "s":
                    print("     ignorado."); continue
            tmpd = tempfile.mkdtemp(prefix="dwfxc_")
            try:
                local = os.path.join(tmpd, "f.dwfx")
                shutil.copyfile(src, local)
                r = dwfx_reparar(local)
                substituir_de_local(src, local, base, backup_root)
                ok += 1
                if r["removeu_assin"]:
                    sem_assin.append(rel)
                print("  [CORRIGIDO  ]", rel, "-> %d folha(s)%s" % (r["folhas"],
                      " (assinatura removida - reassinar)" if r["removeu_assin"] else ""))
            except Exception as e:
                erros += 1; print("  [ERRO       ]", rel, "->", str(e)[:100])
            finally:
                shutil.rmtree(tmpd, ignore_errors=True)
        if ok > ok_antes:
            print("  Originais guardados em:", backup_root)
    print("-" * 64)
    print("RESUMO: corrigidos %d, erros %d" % (ok, erros))
    if sem_assin:
        print("  %d ficaram SEM assinatura: usa [4] Assinar para os reassinar." % len(sem_assin))
    return 0

# ===================== MODO 1: limpar =====================
def iter_sig_fields(fields):
    for f in fields:
        try: ft = f.get("/FT")
        except Exception: ft = None
        if ft == "/Sig":
            yield f
        kids = f.get("/Kids")
        if kids is not None:
            yield from iter_sig_fields(kids)

def clear_sig_field(f):
    for k in ("/V", "/AP", "/AS", "/Lock", "/SV"):
        if k in f:
            del f[k]

def strip_pdfa_meta(pdf):
    if "/Metadata" not in pdf.Root:
        return False
    changed = False
    try:
        with pdf.open_metadata(set_pikepdf_as_editor=False, update_docinfo=False) as meta:
            for key in list(meta.keys()):
                if key.startswith(PDFA_NS):
                    del meta[key]; changed = True
    except Exception:
        pass
    return changed

def clean_pdf(src):
    pdf = pikepdf.open(src)
    was_enc = pdf.is_encrypted
    root = pdf.Root
    sig = 0
    if "/AcroForm" in root:
        af = root.AcroForm
        sfs = list(iter_sig_fields(af.get("/Fields", Array([]))))
        for f in sfs:
            if "/V" in f or "/AP" in f:
                clear_sig_field(f); sig += 1
        if "/SigFlags" in af:
            af.SigFlags = 1 if sfs else 0
    perms = "/Perms" in root
    if perms:
        del root.Perms
    pdfa = strip_pdfa_meta(pdf)
    precisou = (sig > 0) or pdfa or perms or was_enc
    if not precisou:
        pdf.close(); return (False, 0, False, None)
    tmp = src + TMP_CLEAN
    pdf.save(tmp); pdf.close()
    return (True, sig, pdfa, tmp)

# ===================== MODO 2: PDF/A =====================
def pdfaid_part(src):
    try:
        p = pikepdf.open(src)
        v = p.open_metadata().get("pdfaid:part")
        p.close()
        return str(v) if v is not None else None
    except Exception:
        return None

def prepare_gs_assets():
    d = tempfile.mkdtemp(prefix="pdfa_")
    icc = os.path.join(d, "srgb.icc")
    with open(icc, "wb") as f:
        f.write(base64.b64decode(SRGB_ICC_B64))
    icc_ps = icc.replace("\\", "/")
    defps = os.path.join(d, "PDFA_def.ps")
    with open(defps, "w", encoding="ascii") as f:
        f.write("%!\n")
        f.write("[ /Title (Documento) /DOCINFO pdfmark\n")
        f.write("/ICCProfile (%s) def\n" % icc_ps)
        f.write("[/_objdef {icc_PDFA} /type /stream /OBJ pdfmark\n")
        f.write("[{icc_PDFA} << /N 3 >> /PUT pdfmark\n")
        f.write("[{icc_PDFA} ICCProfile (r) file /PUT pdfmark\n")
        f.write("[/_objdef {OutputIntent_PDFA} /type /dict /OBJ pdfmark\n")
        f.write("[{OutputIntent_PDFA} <<\n")
        f.write("  /Type /OutputIntent /S /GTS_PDFA1\n")
        f.write("  /DestOutputProfile {icc_PDFA} /OutputConditionIdentifier (sRGB)\n")
        f.write(">> /PUT pdfmark\n")
        f.write("[{Catalog} <</OutputIntents [ {OutputIntent_PDFA} ]>> /PUT pdfmark\n")
    return d, icc, defps

def convert_pdfa(src, gs_exe, part, icc, defps):
    tmp = src + TMP_PDFA
    cmd = [gs_exe, "-dPDFA=%d" % part, "-dBATCH", "-dNOPAUSE", "-dNOOUTERSAVE",
           "-sColorConversionStrategy=RGB", "-sProcessColorModel=DeviceRGB",
           "-sDEVICE=pdfwrite", "-dPDFACompatibilityPolicy=1",
           "--permit-file-read=%s" % icc, "-o", tmp, defps, src]
    try:
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except Exception as e:
        return (False, None, "gs nao executou: %s" % e)
    if r.returncode == 0 and os.path.exists(tmp) and os.path.getsize(tmp) > 0:
        return (True, tmp, "")
    msg = (r.stdout or b"").decode("utf-8", "replace")[-300:]
    if os.path.exists(tmp):
        try: os.remove(tmp)
        except Exception: pass
    return (False, None, msg.strip())

# ===================== MODO 3: assinar =====================
P11_CANDIDATOS = [
    ("Cartao de Cidadao", "pteidpkcs11.dll"),
    ("SafeNet eToken", "eTPKCS11.dll"),
    ("SafeNet / ePass", "eps2003csp11.dll"),
    ("Gemalto IDPrime", "idprimepkcs11.dll"),
    ("Gemalto Classic", "gclib.dll"),
    ("Athena", "aetpkss1.dll"),
    ("Watchdata", "WDPKCS.dll"),
    ("OpenSC", "opensc-pkcs11.dll"),
]

def _p11_procurar_modulos():
    achados = []
    if os.name == "nt":
        dirs = [os.path.join(os.environ.get("SystemRoot", "C:\\Windows"), d) for d in ("System32", "SysWOW64")]
        for nome, dll in P11_CANDIDATOS:
            for d in dirs:
                p = os.path.join(d, dll)
                if os.path.isfile(p) and p not in [a[1] for a in achados]:
                    achados.append((nome, p))
        # varrimento limitado do Program Files
        for base in (os.environ.get("ProgramFiles", ""), os.environ.get("ProgramFiles(x86)", "")):
            if not base or not os.path.isdir(base):
                continue
            for dp, dn, fns in os.walk(base):
                if dp[len(base):].count(os.sep) >= 3:
                    dn[:] = []
                    continue
                for fn in fns:
                    if fn.lower().endswith(".dll") and "pkcs11" in fn.lower():
                        p = os.path.join(dp, fn)
                        if p not in [a[1] for a in achados]:
                            achados.append((os.path.basename(dp), p))
    else:
        for p in ("/usr/lib/softhsm/libsofthsm2.so", "/usr/lib/x86_64-linux-gnu/opensc-pkcs11.so",
                  "/usr/local/lib/libpteidpkcs11.so"):
            if os.path.isfile(p):
                achados.append((os.path.basename(p), p))
    return achados

def _escolher(lista, titulo, formatar):
    if not lista:
        return None
    if len(lista) == 1:
        print("  %s: %s" % (titulo, formatar(lista[0])))
        return lista[0]
    print("  %s:" % titulo)
    for i, it in enumerate(lista, 1):
        print("     [%d] %s" % (i, formatar(it)))
    while True:
        r = input("  Escolhe o numero: ").strip()
        if r.isdigit() and 1 <= int(r) <= len(lista):
            return lista[int(r) - 1]
        print("  Valor invalido.")

def _extras_assinatura():
    reason = input("  Motivo da assinatura (Enter p/ nenhum): ").strip() or None
    location = input("  Local (Enter p/ nenhum): ").strip() or None
    tsa = None
    while True:
        tsa_url = input("  URL de carimbo temporal TSA (Enter p/ nenhum): ").strip()
        if not tsa_url:
            break
        if not tsa_url.lower().startswith(("http://", "https://")):
            print("  [!] Isso nao parece um endereco. Deve comecar por http:// ou https://.")
            print("      Deixa vazio se nao queres carimbo temporal.")
            continue
        from pyhanko.sign import timestamps
        tsa = timestamps.HTTPTimeStamper(tsa_url)
        break
    return reason, location, tsa


QC_EXT = "1.3.6.1.5.5.7.1.3"   # id-pe-qcStatements (ETSI EN 319 412-5)

def qc_flags(cert):
    """(certificado qualificado, chave em QSCD) lendo QCStatements com parser proprio,
    para nao depender de outras bibliotecas ja estarem carregadas."""
    from asn1crypto import core

    class _QcSt(core.Sequence):
        _fields = [("statement_id", core.ObjectIdentifier),
                   ("statement_info", core.Any, {"optional": True})]

    class _QcSts(core.SequenceOf):
        _child_spec = _QcSt

    qualificado = qscd = False
    try:
        for ext in cert["tbs_certificate"]["extensions"]:
            if ext["extn_id"].dotted != QC_EXT:
                continue
            raw = ext["extn_value"]
            try:
                data = raw.parsed.dump() if hasattr(raw, "parsed") else bytes(raw)
            except Exception:
                data = bytes(raw)
            try:
                sts = _QcSts.load(data)
            except Exception:
                continue
            for st in sts:
                try:
                    oid = st["statement_id"].dotted
                except Exception:
                    continue
                if oid == "0.4.0.1862.1.1":
                    qualificado = True
                elif oid == "0.4.0.1862.1.4":
                    qscd = True
    except Exception:
        pass
    return qualificado, qscd

def analisar_cert_der(der):
    """(e_CA, e_QES, uso, nome) a partir do DER de um certificado."""
    from asn1crypto import x509 as _ax
    c = _ax.Certificate.load(der)
    e_ca = False
    try:
        bc = c.basic_constraints_value
        if bc is not None and bool(bc["ca"]):
            e_ca = True
    except Exception:
        pass
    ku = set()
    try:
        kuv = c.key_usage_value
        if kuv is not None:
            ku = set(kuv.native)
    except Exception:
        pass
    if "non_repudiation" in ku:
        uso = "assinatura"
    elif "digital_signature" in ku:
        uso = "autenticacao"
    elif e_ca:
        uso = "entidade certificadora"
    else:
        uso = "?"
    q, d = qc_flags(c)
    try:
        nome = c.subject.native.get("common_name", "?")
    except Exception:
        nome = "?"
    return e_ca, (q and d), uso, nome

def mostrar_qualificacao(cert):
    """Escreve o veredicto e devolve True se a assinatura sair qualificada (QES)."""
    try:
        titular = cert.subject.native.get("common_name", "?")
        org = cert.subject.native.get("organization_name", "")
    except Exception:
        titular, org = "?", ""
    q, d = qc_flags(cert)
    print()
    print("  Titular : %s%s" % (titular, (" (" + org + ")") if org else ""))
    print("  Certificado qualificado (QcCompliance) : %s" % ("SIM" if q else "NAO"))
    print("  Chave em dispositivo qualificado (QcSSCD): %s" % ("SIM" if d else "NAO"))
    if q and d:
        print("  ==> A assinatura sai QUALIFICADA (QES).")
        return True
    print("  ==> A assinatura NAO sai qualificada; fica AVANCADA.")
    return False

def build_signer_pkcs11():
    import getpass
    try:
        from pyhanko.sign.pkcs11 import PKCS11SignatureConfig, TokenCriteria
        import pkcs11 as p11mod
        from pkcs11 import ObjectClass, Attribute
    except Exception as e:
        print("  [ERRO] Suporte PKCS#11 indisponivel:", e)
        print("         Corre:  pip install \"pyhanko[pkcs11]\"")
        return None
    print()
    print("Assinatura com token USB / cartao (PKCS#11).")
    mods = _p11_procurar_modulos()
    if mods:
        opcoes = mods + [("(escrever caminho manualmente)", None)]
        esc = _escolher(opcoes, "Modulo PKCS#11 detetado", lambda t: "%s  ->  %s" % (t[0], t[1] or ""))
        modulo = esc[1] if esc else None
    else:
        print("  Nenhum modulo PKCS#11 detetado automaticamente.")
        modulo = None
    if not modulo:
        modulo = input("  Caminho do modulo PKCS#11 (.dll/.so): ").strip().strip('"')
    if not os.path.isfile(modulo):
        print("  [ERRO] Modulo nao encontrado:", modulo)
        return None
    try:
        lib = p11mod.lib(modulo)
        tokens = [t.label.strip() for t in lib.get_tokens() if t.label.strip()]
    except Exception as e:
        print("  [ERRO] Nao consegui abrir o modulo PKCS#11:", e)
        return None
    if not tokens:
        print("  [ERRO] Nenhum token/cartao detetado. Esta inserido?")
        return None
    token_label = _escolher(tokens, "Token detetado", lambda t: t)
    cert_label = None
    qes_previsto = None
    cert_id = None
    entradas = []
    try:
        tok = lib.get_token(token_label=token_label)
        with tok.open() as s:   # sem PIN: os certificados sao objetos publicos
            for o in s.get_objects({Attribute.CLASS: ObjectClass.CERTIFICATE}):
                try:
                    lab = o[Attribute.LABEL]
                except Exception:
                    continue
                if not lab or lab in [e[0] for e in entradas]:
                    continue
                try:
                    der = o[Attribute.VALUE]
                    e_ca, qes, uso, nome = analisar_cert_der(der)
                except Exception:
                    e_ca, qes, uso, nome = False, False, "?", "?"
                if e_ca:
                    continue   # certificados de entidade certificadora nao servem para assinar
                try:
                    cid = bytes(o[Attribute.ID])
                except Exception:
                    cid = None
                entradas.append((lab, qes, uso, nome, cid))
    except Exception:
        pass
    if entradas:
        # o certificado de assinatura qualificada aparece primeiro
        # ordem estavel: qualificados primeiro, depois os de assinatura, depois por nome
        entradas.sort(key=lambda e: (not e[1], e[2] != "assinatura", e[0]))
        def fmt(e):
            lab, qes, uso, nome = e[0], e[1], e[2], e[3]
            marca = "  <== QUALIFICADO (QES)" if qes else ""
            return "%s  |  %s  |  uso: %s%s" % (lab, nome[:34], uso, marca)
        esc = _escolher(entradas, "Certificados que podem assinar", fmt)
        if esc:
            cert_label, qes_previsto, cert_id = esc[0], esc[1], esc[4]
    if not cert_label:
        cert_label = input("  Label do certificado no token: ").strip()
    if qes_previsto is False:
        print()
        print("  [!] Este certificado NAO produz assinatura qualificada (fica avancada).")
        if input("  Continuar mesmo assim? (S/N): ").strip().lower() != "s":
            print("  Cancelado.")
            return None
    # Como e pedido o PIN. O modulo do Cartao de Cidadao NAO aceita o PIN por
    # programa: gere ele proprio as janelas de PIN (Manual do SDK, seccao PKCS#11).
    e_cc = "pteid" in os.path.basename(modulo).lower()
    print()
    print("  Como deve ser pedido o PIN?")
    print("     [1] O proprio cartao/middleware pede numa janela   <- Cartao de Cidadao")
    print("     [2] Escrever o PIN aqui                            <- tokens USB")
    sug = "1" if e_cc else "2"
    esc_pin = input("  Opcao (1/2) [%s]: " % sug).strip() or sug
    pin = None
    if esc_pin == "2":
        print()
        print("  [!] Escreve o PIN com atencao: a maioria dos cartoes bloqueia ao fim de")
        print("      3 tentativas erradas (no Cartao de Cidadao e o PIN de ASSINATURA).")
        print("      Esta ferramenta so faz UMA tentativa por execucao.")
        pin = getpass.getpass("  PIN (nao aparece no ecra): ")
    else:
        print()
        print("  A janela do cartao vai aparecer para introduzires o PIN de ASSINATURA.")
        if e_cc:
            print("  Nota: o Cartao de Cidadao pede o PIN a CADA documento - e o requisito")
            print("        de controlo exclusivo da assinatura qualificada.")
    reason, location, tsa = _extras_assinatura()
    from pyhanko.sign.pkcs11 import PKCS11PinEntryMode
    extra = {"user_pin": pin} if pin else {"user_pin": None,
                                           "prompt_pin": PKCS11PinEntryMode.SKIP}
    if cert_id:
        # no Cartao de Cidadao a chave privada tem nome diferente do certificado;
        # o identificador (CKA_ID) e o que os liga de forma fiavel
        cfg = PKCS11SignatureConfig(module_path=modulo,
                                    token_criteria=TokenCriteria(label=token_label),
                                    cert_id=cert_id, key_id=cert_id, **extra)
    else:
        cfg = PKCS11SignatureConfig(module_path=modulo,
                                    token_criteria=TokenCriteria(label=token_label),
                                    cert_label=cert_label, **extra)
    return {"p11": cfg, "signer": None, "pin": pin, "cert_label": cert_label,
            "reason": reason, "location": location, "tsa": tsa}

def build_signer_pfx():
    import getpass
    try:
        from pyhanko.sign import signers
    except Exception as e:
        print("  [ERRO] pyHanko indisponivel:", e)
        return None
    print()
    print("Assinatura com ficheiro de certificado (.pfx / .p12).")
    print("AVISO: uma chave em ficheiro NAO e um dispositivo qualificado (QSCD).")
    print("       A assinatura sai AVANCADA, nao qualificada.")
    pfx = input("  Caminho do certificado .pfx/.p12: ").strip().strip('"')
    if not os.path.isfile(pfx):
        print("  [ERRO] Certificado nao encontrado:", pfx)
        return None
    pw = getpass.getpass("  Palavra-passe do certificado (nao aparece no ecra): ").encode("utf-8")
    try:
        signer = signers.SimpleSigner.load_pkcs12(pfx, passphrase=pw)
    except Exception as e:
        print("  [ERRO] Nao consegui abrir o certificado (palavra-passe errada?):", e)
        return None
    if signer is None:
        print("  [ERRO] Certificado invalido ou sem chave privada.")
        return None
    try:
        if not mostrar_qualificacao(signer.signing_cert):
            r = input("  Continuar mesmo assim? (S/N): ").strip().lower()
            if r != "s":
                print("  Cancelado.")
                return None
    except Exception:
        pass
    reason, location, tsa = _extras_assinatura()
    return {"p11": None, "signer": signer, "reason": reason, "location": location, "tsa": tsa,
            "pfx_path": pfx, "pfx_pw": pw.decode("utf-8")}

def build_signer_interactive():
    print()
    print("Como queres assinar?")
    print("   [1] Token USB / cartao (PKCS#11)   -> QUALIFICADA (se o certificado for qualificado)")
    print("   [2] Ficheiro .pfx / .p12           -> avancada, NAO qualificada")
    op = input("Opcao (1/2): ").strip()
    if op == "2":
        return build_signer_pfx()
    return build_signer_pkcs11()

def _pyhanko():
    from pyhanko.sign import signers, fields
    from pyhanko.sign.signers import PdfSignatureMetadata
    from pyhanko.pdf_utils.incremental_writer import IncrementalPdfFileWriter
    return signers, fields, PdfSignatureMetadata, IncrementalPdfFileWriter

def has_signature(src):
    p = pikepdf.open(src); yes = False
    if "/AcroForm" in p.Root:
        for f in p.Root.AcroForm.get("/Fields", []):
            if f.get("/FT") == "/Sig" and "/V" in f:
                yes = True; break
    p.close(); return yes

def first_empty_sig_field(src):
    p = pikepdf.open(src); name = None
    if "/AcroForm" in p.Root:
        for f in p.Root.AcroForm.get("/Fields", []):
            if f.get("/FT") == "/Sig" and "/V" not in f:
                name = str(f.get("/T")); break
    p.close(); return name

def _erro_de_login(e):
    txt = (type(e).__name__ + " " + str(e)).lower()
    return "notloggedin" in txt or "not logged in" in txt or "user_not_logged_in" in txt

def sign_file(src, cfg):
    """Assina; se o cartao exigir autenticacao por assinatura, ativa-a na mesma sessao."""
    try:
        return _sign_once(src, cfg)
    except Exception as e:
        if cfg.get("pin") and not cfg.get("reauth") and _erro_de_login(e):
            try:
                cfg["signer"]._sign_kwargs = {"pin": cfg["pin"]}
                cfg["reauth"] = True
                print("      (este cartao exige autenticacao a cada assinatura - ativada)")
                return _sign_once(src, cfg)
            except Exception:
                raise
        raise

def _sign_once(src, cfg):
    signers, fields, PdfSignatureMetadata, IncrementalPdfFileWriter = _pyhanko()
    field = first_empty_sig_field(src)
    invisible = field is None
    tmp = src + TMP_SIGN
    with open(src, "rb") as f:
        w = IncrementalPdfFileWriter(f)
        if invisible:
            field = "AssinaturaDigital"
            fields.append_signature_field(w, fields.SigFieldSpec(sig_field_name=field))
        meta = PdfSignatureMetadata(field_name=field, reason=cfg["reason"],
                                    location=cfg["location"], subfilter=fields.SigSeedSubFilter.PADES)
        pdf_signer = signers.PdfSigner(meta, signer=cfg["signer"], timestamper=cfg["tsa"])
        with open(tmp, "wb") as out:
            pdf_signer.sign_pdf(w, output=out)
    return tmp, field, invisible

# ===================== DEPENDENCIAS =====================
GS_FALLBACK = "gs10071"   # usado se nao der para perguntar qual e a versao mais recente

def encontrar_gs():
    """Procura o Ghostscript no PATH e nas pastas habituais."""
    import shutil, glob
    for nome in ("gswin64c", "gswin32c", "gs"):
        p = shutil.which(nome)
        if p:
            return p
    if os.name == "nt":
        padroes = []
        for base in (os.environ.get("ProgramFiles", ""), os.environ.get("ProgramFiles(x86)", "")):
            if base:
                padroes.append(os.path.join(base, "gs", "*", "bin", "gswin64c.exe"))
                padroes.append(os.path.join(base, "gs", "*", "bin", "gswin32c.exe"))
        achados = []
        for pad in padroes:
            achados.extend(glob.glob(pad))
        if achados:
            achados.sort()
            return achados[-1]     # a versao mais recente
    return None

def _tem_modulo(nome):
    import importlib
    try:
        importlib.import_module(nome)
        return True
    except Exception:
        return False

def estado_dependencias():
    """[(nome, instalado, para_que_serve, chave)]"""
    gs = encontrar_gs()
    return [
        ("pikepdf",        _tem_modulo("pikepdf"), "ler e alterar PDFs (obrigatorio)",      "pip:pikepdf"),
        ("pyHanko",        _tem_modulo("pyhanko"), "assinar digitalmente",                  "pip:pyhanko"),
        ("python-pkcs11",  _tem_modulo("pkcs11"),  "assinar com token USB ou cartao",       "pip:pkcs11"),
        ("Ghostscript",    bool(gs),               "converter para PDF/A" + ((" [" + gs + "]") if gs else ""), "gs"),
    ]

def _correr(cmd, descricao):
    print("   ->", descricao)
    try:
        r = subprocess.run(cmd)
        return r.returncode == 0
    except Exception as e:
        print("      falhou:", e)
        return False

def instalar_pip(pacotes):
    """Instala pelo pip, tentando variantes conforme o tipo de instalacao de Python."""
    # --prefer-binary: se a versao mais recente nao tiver pacote pronto para esta
    # versao de Python, usa a anterior em vez de tentar compilar (falharia no Windows)
    base = [sys.executable, "-m", "pip", "install", "--upgrade", "--prefer-binary"]
    tentativas = [
        (base + ["--user"] + pacotes, "pip install --user"),
        (base + pacotes, "pip install (sem --user; ambientes virtuais)"),
        (base + ["--user", "--break-system-packages"] + pacotes,
         "pip install --break-system-packages"),
    ]
    for cmd, desc in tentativas:
        if _correr(cmd, desc + ": " + " ".join(pacotes)):
            return True
        print("      nao resultou; a tentar outra forma")
    print("      [ERRO] nao consegui instalar:", " ".join(pacotes))
    return False

def instalar_ghostscript():
    """Instala o Ghostscript: tenta o winget e, se falhar, o instalador oficial."""
    if os.name != "nt":
        print("   -> neste sistema instala-se pelo gestor de pacotes (ex.: apt install ghostscript)")
        return False
    import shutil as _sh
    if _sh.which("winget"):
        if _correr(["winget", "install", "-e", "--id", "ArtifexSoftware.GhostScript",
                    "--accept-source-agreements", "--accept-package-agreements"],
                   "winget install Ghostscript"):
            if encontrar_gs():
                return True
        print("      o winget nao resolveu; vou buscar o instalador oficial")
    # descarregar o instalador oficial (repositorio de downloads da Artifex)
    import urllib.request, json as _json, tempfile as _tf
    tag = GS_FALLBACK
    try:
        req = urllib.request.Request(
            "https://api.github.com/repos/ArtifexSoftware/ghostpdl-downloads/releases/latest",
            headers={"User-Agent": "pdf-ferramentas"})
        with urllib.request.urlopen(req, timeout=20) as r:
            tag = _json.loads(r.read().decode("utf-8")).get("tag_name") or GS_FALLBACK
    except Exception:
        print("      (nao consegui perguntar a versao mais recente; uso a %s)" % GS_FALLBACK)
    url = ("https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/"
           "%s/%sw64.exe" % (tag, tag))
    destino = os.path.join(_tf.gettempdir(), "%sw64.exe" % tag)
    print("   -> a descarregar", url)
    try:
        urllib.request.urlretrieve(url, destino)
    except Exception as e:
        print("      falhou o download:", e)
        print("      instala a mao a partir de https://ghostscript.com/releases/gsdnld.html")
        return False
    print("   -> a instalar (pode aparecer o pedido de permissao do Windows)")
    try:
        subprocess.run([destino, "/S"])
    except Exception as e:
        print("      falhou a instalacao:", e)
        return False
    return bool(encontrar_gs())

def modo_dependencias(auto=False):
    """Mostra o estado das dependencias e instala as que faltam."""
    print()
    print("=" * 60)
    print("DEPENDENCIAS")
    print("=" * 60)
    print("  Python: %s  (%s)" % (sys.version.split()[0], sys.executable))
    estado = estado_dependencias()
    for nome, ok, para, _k in estado:
        print("  [%s] %-14s %s" % ("OK   " if ok else "FALTA", nome, para))
    # modulos PKCS#11 detetados (informativo)
    try:
        mods = _p11_procurar_modulos()
        if mods:
            print()
            print("  Modulos de cartao/token encontrados:")
            for n, p in mods[:4]:
                print("     -", n, "->", p)
    except Exception:
        pass

    faltam = [e for e in estado if not e[1]]
    if not faltam:
        print()
        print("  Esta tudo instalado.")
        return 0

    print()
    print("  Em falta: " + ", ".join(e[0] for e in faltam))
    if not auto:
        if input("  Instalar tudo o que falta agora? (S/N): ").strip().lower() != "s":
            print("  Nada instalado.")
            return 0
    print()
    pacotes = []
    for nome, ok, _p, chave in faltam:
        if chave == "pip:pikepdf":
            pacotes.append("pikepdf")
        elif chave in ("pip:pyhanko", "pip:pkcs11"):
            if "pyhanko[pkcs11]" not in pacotes:
                pacotes.append("pyhanko[pkcs11]")
    if pacotes:
        instalar_pip(pacotes)
    if any(e[3] == "gs" for e in faltam):
        instalar_ghostscript()

    print()
    print("  --- estado depois da instalacao ---")
    ainda = []
    for nome, ok, para, _k in estado_dependencias():
        print("  [%s] %-14s" % ("OK   " if ok else "FALTA", nome))
        if not ok:
            ainda.append(nome)
    if ainda:
        print()
        print("  Ainda em falta:", ", ".join(ainda))
        print("  Fecha e volta a abrir esta janela: as instalacoes novas so aparecem")
        print("  depois de reiniciar o programa.")
    else:
        print()
        print("  Tudo pronto. Fecha e volta a abrir para o programa usar as novidades.")
    return 0

# ===================== MODO: VERIFICAR =====================
def dwfx_assinado(caminho):
    """DWFx/XPS sao contentores OPC: a assinatura vive na parte _xmlsignatures."""
    import zipfile
    try:
        with zipfile.ZipFile(caminho) as z:
            for nome in z.namelist():
                if "_xmlsignatures/" in nome:
                    return True
            try:
                ct = z.read("[Content_Types].xml").decode("utf-8", "replace")
                if "digital-signature" in ct:
                    return True
            except KeyError:
                pass
    except Exception:
        return None
    return False

def _qes_das_assinaturas(caminho):
    """True se TODAS as assinaturas forem qualificadas; None se nao der para saber."""
    try:
        from pyhanko.pdf_utils.reader import PdfFileReader
    except Exception:
        return None
    try:
        with open(caminho, "rb") as f:
            sigs = PdfFileReader(f).embedded_signatures
            if not sigs:
                return None
            todas = True
            for s in sigs:
                q, d = qc_flags(s.signer_cert)
                if not (q and d):
                    todas = False
            return todas
    except Exception:
        return None

def verificar_pdf(caminho):
    """Le a estrutura do PDF: nivel de PDF/A, numero de assinaturas e se sao qualificadas."""
    try:
        pdf = pikepdf.open(caminho)
    except Exception as e:
        return {"pdfa": "?", "sig": None, "qes": None, "erro": str(e)[:60]}
    try:
        nivel = pdf.open_metadata().get("pdfaid:part")
    except Exception:
        nivel = None
    try:
        conf = pdf.open_metadata().get("pdfaid:conformance") or ""
    except Exception:
        conf = ""
    n = 0
    try:
        if "/AcroForm" in pdf.Root:
            for f in pdf.Root.AcroForm.get("/Fields", []):
                if f.get("/FT") == "/Sig" and "/V" in f:
                    n += 1
    except Exception:
        pass
    pdf.close()
    if n == 0:
        # rede de seguranca: assinaturas fora do AcroForm aparecem sempre como /ByteRange
        try:
            with open(caminho, "rb") as fh:
                if b"/ByteRange" in fh.read():
                    n = -1     # -1 = assinado, contagem incerta
        except Exception:
            pass
    return {"pdfa": ("%s%s" % (nivel, conf)) if nivel else None,
            "sig": n, "qes": (_qes_das_assinaturas(caminho) if n else None), "erro": None}

def modo_verificar(targets, gravar_csv=True):
    linhas = []
    for target in targets:
        t = os.path.abspath(target)
        base = t if os.path.isdir(t) else os.path.dirname(t)
        ficheiros = []
        if os.path.isfile(t):
            ficheiros = [t]
        else:
            for dp, dn, fns in os.walk(t):
                dn[:] = [d for d in dn if not d.startswith("_ORIGINAIS_")]
                for fn in sorted(fns):
                    if fn.lower().endswith((".pdf", ".dwfx")):
                        ficheiros.append(os.path.join(dp, fn))
        print("-" * 72)
        print("A analisar:", t)
        for caminho in ficheiros:
            rel = os.path.relpath(caminho, base)
            ext = os.path.splitext(caminho)[1].lower()
            if ext == ".pdf":
                r = verificar_pdf(caminho)
                pdfa = r["pdfa"] or "NAO"
                if r["erro"]:
                    est_sig = "ERRO"
                elif r["sig"] == -1:
                    est_sig = "sim"
                elif r["sig"]:
                    est_sig = "sim (%d)" % r["sig"]
                else:
                    est_sig = "NAO"
                qes = "" if r["qes"] is None else ("QES" if r["qes"] else "nao-QES")
                val = ""; expirado = False
                if pdftotext_exe():
                    try:
                        vf, sem_txt = pdf_validade(caminho, pdftotext_exe())
                        if vf is not None:
                            val = vf.strftime("%d-%m-%Y")
                            expirado = vf < datetime.date.today()
                        elif sem_txt:
                            val = "sem texto"
                    except Exception:
                        pass
                linhas.append({"f": rel, "tipo": "PDF", "pdfa": pdfa, "sig": est_sig,
                               "qes": qes, "erro": r["erro"] or "", "caminho": caminho,
                               "val": val, "exp": expirado, "unid": ""})
            else:
                a = dwfx_assinado(caminho)
                unid = ""; folhas_mau = []
                try:
                    info = dwfx_folhas(caminho)
                    if a is not None:
                        a = info["assinado"]
                    folhas_mau = _folhas_mau(info)
                    unid = ("%d a corrigir" % len(folhas_mau)) if folhas_mau else "ok (%d)" % len(info["folhas"])
                except Exception:
                    unid = "?"
                est_sig = "ERRO" if a is None else ("sim" if a else "NAO")
                linhas.append({"f": rel, "tipo": "DWFX", "pdfa": "n/a", "sig": est_sig,
                               "qes": "", "erro": "", "caminho": caminho,
                               "val": "", "exp": False, "unid": unid, "mau": folhas_mau})

    if not linhas:
        print("Nenhum ficheiro .pdf ou .dwfx encontrado.")
        return 0

    larg = min(max([len(l["f"]) for l in linhas] + [8]), 52)
    print()
    if not pdftotext_exe():
        print("  Aviso: pdftotext.exe (Poppler) nao encontrado -> VALIDADE nao verificada.")
        print("         Poe o pdftotext.exe na pasta deste .bat ou no PATH.")
    print("  %-*s  %-5s  %-7s  %-9s  %-7s  %-13s  %s" % (larg, "FICHEIRO", "TIPO", "PDF/A", "ASSINADO", "QUALIF.", "VALIDADE", "UNIDADES"))
    print("  " + "-" * (larg + 64))
    for l in linhas:
        nome = l["f"] if len(l["f"]) <= larg else "..." + l["f"][-(larg - 3):]
        v = l["val"] + (" EXPIR." if l["exp"] else "")
        print("  %-*s  %-5s  %-7s  %-9s  %-7s  %-13s  %s" % (larg, nome, l["tipo"], l["pdfa"], l["sig"], l["qes"], v, l["unid"]))

    expirados = [l for l in linhas if l["exp"]]
    dwfx_mau = [l for l in linhas if l.get("mau")]
    sem_pdfa = [l for l in linhas if l["tipo"] == "PDF" and l["pdfa"] == "NAO"]
    sem_sig = [l for l in linhas if l["sig"] == "NAO"]
    erros = [l for l in linhas if l["sig"] == "ERRO" or l["erro"]]
    nao_qes = [l for l in linhas if l["qes"] == "nao-QES"]

    print()
    print("=" * 72)
    print("RESUMO")
    print("  Ficheiros analisados :", len(linhas))
    print("  NAO estao em PDF/A   :", len(sem_pdfa))
    print("  NAO estao assinados  :", len(sem_sig))
    print("  PDF com validade EXPIRADA :", len(expirados))
    print("  DWFx com folhas a corrigir:", len(dwfx_mau))
    if nao_qes:
        print("  Assinados mas NAO qualificados :", len(nao_qes))
    if erros:
        print("  Com erro de leitura  :", len(erros))
    if expirados:
        print()
        print("--- PDF com validade EXPIRADA ---")
        for l in expirados:
            print("   [ate %s] %s" % (l["val"], l["f"]))
        print("   (data lida no documento; confirma se nao houve renovacao mais recente)")
    if dwfx_mau:
        print()
        print("--- DWFx com folhas a corrigir (usa [8]) ---")
        for l in dwfx_mau:
            print("   ", l["f"])
            for fl in l["mau"]:
                p = []
                if fl["unidades_unknown"]: p.append("unidades=Unknown")
                if fl["precisao_auto"]: p.append("precisao=Automatic")
                print("      [!] %s : %s" % (_html.unescape(fl["nome"]), ", ".join(p)))
    for titulo, grupo in (("NAO estao em PDF/A", sem_pdfa),
                          ("NAO estao assinados", sem_sig),
                          ("Assinados mas NAO qualificados", nao_qes),
                          ("Com erro de leitura", erros)):
        if grupo:
            print()
            print("--- %s ---" % titulo)
            for l in grupo:
                print("   [%s] %s%s" % (l["tipo"], l["f"], (" -> " + l["erro"]) if l["erro"] else ""))

    if gravar_csv and linhas:
        base = os.path.abspath(targets[0])
        base = base if os.path.isdir(base) else os.path.dirname(base)
        csvp = os.path.join(base, "RELATORIO_PDF_%s.csv" %
                            datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
        try:
            import csv as _csv
            with open(csvp, "w", newline="", encoding="utf-8-sig") as fh:
                w = _csv.writer(fh, delimiter=";")
                w.writerow(["Ficheiro", "Tipo", "PDF/A", "Assinado", "Qualificada", "Validade", "Expirado", "Unidades DWFx", "Erro"])
                for l in linhas:
                    w.writerow([l["f"], l["tipo"], l["pdfa"], l["sig"], l["qes"], l["val"],
                                "SIM" if l["exp"] else "", l["unid"], l["erro"]])
            print()
            print("  Relatorio gravado em:", csvp)
        except Exception as e:
            print("  (nao consegui gravar o CSV:", e, ")")
    return 0

# ===================== comum =====================
def backup_and_replace(src, tmp, folder_root, backup_root):
    rel = os.path.relpath(src, folder_root)
    bkp = os.path.join(backup_root, rel)
    os.makedirs(os.path.dirname(bkp), exist_ok=True)
    shutil.copy2(src, bkp)
    os.replace(tmp, src)

def process_file(src, mode, part, gs, icc, defps, cfg, folder_root, backup_root, stats, falhas):
    rel = os.path.relpath(src, folder_root)
    stats["total"] += 1
    invisible = False
    sfield = ""
    if mode == "limpar":
        try:
            precisou, sig, pdfa, tmp = clean_pdf(src)
        except pikepdf.PasswordError:
            stats["erros"] += 1; falhas.append((rel, "protegido por palavra-passe")); print("  [ERRO senha ]", rel); return
        except Exception as e:
            stats["erros"] += 1; falhas.append((rel, str(e))); print("  [ERRO       ]", rel, "->", e); return
        if not precisou:
            stats["ja"] += 1; print("  [ja limpo   ]", rel); return
        tmp_final = tmp
    elif mode == "pdfa":
        if pdfaid_part(src) == str(part):
            stats["ja"] += 1; print("  [ja PDF/A-%d ]" % part, rel); return
        ok, tmp, msg = convert_pdfa(src, gs, part, icc, defps)
        if not ok:
            stats["erros"] += 1; falhas.append((rel, "conversao falhou: " + (msg or "")[:150])); print("  [ERRO GS    ]", rel); return
        tmp_final = tmp; sig = 0; pdfa = True
    else:
        if has_signature(src):
            stats["ja"] += 1; print("  [ja assinado]", rel); return
        try:
            tmp, sfield, invisible = sign_file(src, cfg)
        except Exception as e:
            stats["erros"] += 1; falhas.append((rel, "assinatura falhou: " + str(e)[:150])); print("  [ERRO assin ]", rel, "->", str(e)[:90]); return
        tmp_final = tmp
    try:
        backup_and_replace(src, tmp_final, folder_root, backup_root)
    except Exception as e:
        stats["erros"] += 1; falhas.append((rel, "falha gravar (aberto no Acrobat?): " + str(e)))
        if tmp_final and os.path.exists(tmp_final): os.remove(tmp_final)
        print("  [ERRO gravar]", rel, "->", e); return
    stats["ok"] += 1
    if mode == "limpar":
        stats["sig"] += sig; stats["pdfa"] += (1 if pdfa else 0)
        marcas = []
        if sig: marcas.append("%d assinatura(s)" % sig)
        if pdfa: marcas.append("PDF/A")
        print("  [LIMPO      ]", rel, "->", ", ".join(marcas) or "nada extra")
    elif mode == "pdfa":
        stats["pdfa"] += 1; print("  [PDF/A-%d    ]" % part, rel)
    else:
        stats["sig"] += 1
        print("  [ASSINADO   ]", rel, "->", ("invisivel" if invisible else "campo " + sfield))

def executar(mode, part, gs, targets, cfg=None, tipos=("pdf", "dwfx")):
    """Corre uma operacao (limpar / pdfa / assinar) sobre os alvos."""
    ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    prefix = {"limpar": "_ORIGINAIS_ASSINADOS_", "pdfa": "_ORIGINAIS_ANTES_PDFA_",
              "assinar": "_ORIGINAIS_ANTES_ASSINAR_"}[mode]
    stats = {"total": 0, "ok": 0, "ja": 0, "erros": 0, "sig": 0, "pdfa": 0}
    falhas = []; backups = set()
    tmpd = icc = defps = None
    if mode == "pdfa":
        tmpd, icc, defps = prepare_gs_assets()
    label = {"limpar": "Remover assinaturas + retirar PDF/A",
             "pdfa": "Converter para PDF/A-%d" % part,
             "assinar": "Assinar digitalmente"}[mode]
    print("Operacao:", label)
    for target in targets:
        t = os.path.abspath(target)
        base = t if os.path.isdir(t) else os.path.dirname(t)
        backup_root = os.path.join(base, prefix + ts)
        antes = stats["ok"]
        if not os.path.exists(t):
            print("[ignorado] caminho invalido:", t); continue
        print("-" * 64); print(("Pasta:" if os.path.isdir(t) else "Ficheiro:"), t)
        for src in (_listar(t, (".pdf",)) if (mode != "assinar" or "pdf" in tipos) else []):
            if mode == "assinar" and cfg.get("saltar_nao_pdfa") and pdfaid_part(src) is None:
                stats["total"] += 1; stats["saltados"] = stats.get("saltados", 0) + 1
                print("  [saltado: nao e PDF/A]", os.path.relpath(src, base)); continue
            process_file(src, mode, part, gs, icc, defps, cfg, base, backup_root, stats, falhas)
        if mode == "assinar" and "dwfx" in tipos:
            assinar_dwfx_lote(_listar(t, (".dwfx",)), cfg, base, backup_root, stats, falhas)
        if stats["ok"] > antes:
            backups.add(backup_root)
    if tmpd: shutil.rmtree(tmpd, ignore_errors=True)
    print("-" * 64); print("RESUMO")
    print("  Ficheiros encontrados:" if mode == "assinar" else "  PDFs encontrados :", stats["total"])
    if stats.get("saltados"):
        print("  Saltados (nao PDF/A):", stats["saltados"])
    if mode == "limpar":
        print("  Limpos           :", stats["ok"], "(assinaturas removidas: %d ; PDF/A retirado em %d)" % (stats["sig"], stats["pdfa"]))
        print("  Ja estavam limpos:", stats["ja"])
    elif mode == "pdfa":
        print("  Convertidos      :", stats["ok"]); print("  Ja eram PDF/A-%d :" % part, stats["ja"])
    else:
        print("  Assinados        :", stats["ok"]); print("  Ja assinados     :", stats["ja"])
    print("  Erros            :", stats["erros"])
    for b in sorted(backups):
        print("  Originais guardados em:", b)
    if falhas:
        print("  Com problema:")
        for rel, mot in falhas:
            print("     -", rel, "->", mot)
    return 0

def _com_sessao_assinatura(cfg, funcao):
    """Corre 'funcao' com a sessao do token aberta (PIN pedido uma vez)."""
    if not cfg.get("p11"):
        return funcao()
    from pyhanko.sign.pkcs11 import PKCS11SigningContext as _Ctx
    import dataclasses as _dc
    try:
        try:
            ctx = _Ctx(cfg["p11"]); signer = ctx.__enter__()
        except Exception:
            if cfg["p11"].cert_id is not None and cfg.get("cert_label"):
                print("  (a chave nao aparece pelo identificador; a tentar pelo nome)")
                cfg["p11"] = _dc.replace(cfg["p11"], cert_id=None, key_id=None,
                                         cert_label=cfg["cert_label"], key_label=None)
                ctx = _Ctx(cfg["p11"]); signer = ctx.__enter__()
            else:
                raise
    except Exception as e:
        print()
        print("[ERRO] Nao consegui abrir sessao com o token/cartao:")
        print("      ", str(e)[:200])
        print()
        print("  O que tentar:")
        if "private key" in str(e).lower():
            print("   - troca a forma de pedir o PIN: se escolheste 'o cartao pede numa")
            print("     janela', tenta 'escrever o PIN aqui' (ou ao contrario). Alguns")
            print("     modulos so mostram a chave depois de autenticado.")
        print("   - fecha a app Autenticacao.gov, o Adobe Reader e o browser: costumam")
        print("     ficar com o leitor ocupado")
        print("   - confirma que o cartao esta bem inserido (usa o leitor de contacto;")
        print("     em modo contactless o novo Cartao de Cidadao exige o codigo CAN)")
        print("   - no Cartao de Cidadao o PIN de ASSINATURA e diferente do de autenticacao")
        print()
        print("  Nota: para o Cartao de Cidadao, a aplicacao oficial Autenticacao.gov")
        print("        assina varios PDFs de uma vez com uma unica introducao de PIN.")
        return 1
    try:
        cfg["signer"] = signer
        try:
            cfg["signer_tp"] = hashlib.sha1(signer.signing_cert.dump()).hexdigest().upper()
        except Exception:
            pass
        if not mostrar_qualificacao(signer.signing_cert):
            if input("  Continuar mesmo assim? (S/N): ").strip().lower() != "s":
                print("  Cancelado.")
                return 1
        print()
        return funcao()
    finally:
        try: ctx.__exit__(None, None, None)
        except Exception: pass

def _assinar_tudo(targets, cfg, part, gs):
    """PDF dentro da sessao do cartao (PKCS#11); DWFx depois de a fechar,
    para o cartao nao ser usado por dois programas ao mesmo tempo."""
    n_pdf = _contar(targets, (".pdf",)); n_dwfx = _contar(targets, (".dwfx",))
    r = 0
    if n_pdf:
        r = _com_sessao_assinatura(cfg, lambda: executar("assinar", part, gs, targets, cfg, tipos=("pdf",)))
    if n_dwfx:
        if r == 1 and n_pdf:
            if input("  Os PDF nao foram assinados. Assinar os DWFx na mesma? (S/N): ").strip().lower() != "s":
                return r
        print()
        print("### Assinar os DWFx ###")
        r2 = executar("assinar", part, gs, targets, cfg, tipos=("dwfx",))
        r = r or r2
    return r

def _perguntas_assinar(targets, cfg):
    """Antes de assinar: PDF que nao sao PDF/A e DWFx com unidades por corrigir."""
    pdfs = [s for t in targets for s in _listar(os.path.abspath(t), (".pdf",))]
    sem = [s for s in pdfs if pdfaid_part(s) is None]
    if sem:
        print()
        print("  %d PDF NAO estao em PDF/A, por exemplo:" % len(sem))
        for s in sem[:5]:
            print("     -", os.path.basename(s))
        print("     [1] saltar esses (so assina os PDF/A)   <- recomendado")
        print("     [2] assinar todos na mesma")
        print("     (para os converter primeiro usa [3] ou o fluxo completo [5])")
        cfg["saltar_nao_pdfa"] = (input("  Opcao (1/2) [1]: ").strip() or "1") != "2"
    mau = 0
    for t in targets:
        for s in _listar(os.path.abspath(t), (".dwfx",)):
            try:
                info = dwfx_folhas(s)
                if not info["assinado"] and _folhas_mau(info):
                    mau += 1
            except Exception:
                pass
    if mau:
        print()
        print("  %d DWFx por assinar tem folhas com unidades/precisao por corrigir." % mau)
        print("  Depois de assinado ja nao se pode corrigir sem perder a assinatura.")
        cfg["dwfx_corrigir"] = (input("  Corrigir (metros / 0.00) antes de assinar? (S/N) [S]: ").strip().lower() or "s") == "s"

def main(mode, part, gs, targets):
    mode = {"1": "ver", "2": "limpar", "3": "pdfa", "4": "assinar", "5": "fluxo",
            "7": "deps", "8": "dwfx"}.get(str(mode).strip(), str(mode))
    if mode == "deps":
        return modo_dependencias()
    if mode == "deps_auto":
        return modo_dependencias(auto=False)
    targets = [t for t in targets if str(t).strip()]
    if not targets:
        print("[ERRO] Nada para processar."); return 1
    if pikepdf is None:
        print("[ERRO] Falta a biblioteca pikepdf.")
        print("       Escolhe a opcao [7] do menu para instalar as dependencias.")
        return 1
    if mode in ("pdfa", "fluxo"):
        if not gs or not os.path.isfile(gs):
            achado = encontrar_gs()
            if achado:
                gs = achado
            elif mode == "pdfa" or mode == "fluxo":
                print("[ERRO] Ghostscript nao encontrado (necessario para PDF/A).")
                print("       Escolhe a opcao [7] do menu para o instalar.")
                return 1

    if mode == "ver":
        return modo_verificar(targets)

    if mode == "dwfx":
        return corrigir_dwfx(targets)

    if mode == "assinar":
        n_pdf = _contar(targets, (".pdf",)); n_dwfx = _contar(targets, (".dwfx",))
        print("Encontrados: %d PDF e %d DWFx." % (n_pdf, n_dwfx))
        if n_pdf + n_dwfx == 0:
            print("Nada para assinar."); return 0
        cfg = build_signer_interactive() if n_pdf else build_signer_dwfx_only()
        if not cfg:
            return 1
        _perguntas_assinar(targets, cfg)
        return _assinar_tudo(targets, cfg, part, gs)

    if mode == "fluxo":
        print("=" * 64)
        print("FLUXO COMPLETO, por esta ordem:")
        print("   1. limpar   - tirar assinaturas antigas e o PDF/A (PDF)")
        print("   2. PDF/A-%d  - converter para arquivo (PDF)" % part)
        print("   3. assinar  - assinar todos os PDF e DWFx")
        print("               (DWFx com unidades erradas sao corrigidos antes; se ja")
        print("                estavam assinados, perdem essa assinatura e sao reassinados")
        print("                por ti. DWFx assinados e com unidades certas ficam como estao)")
        print("   4. verificar - relatorio final")
        print()
        print("A ordem importa: converter para PDF/A achata o documento e apagaria")
        print("assinaturas ja aplicadas, por isso assina-se no fim.")
        print("=" * 64)
        if input("Avancar? (S/N): ").strip().lower() != "s":
            print("Cancelado."); return 0
        n_pdf = _contar(targets, (".pdf",))
        cfg = build_signer_interactive() if n_pdf else build_signer_dwfx_only()
        if not cfg:
            return 1
        cfg["dwfx_corrigir"] = True
        print(); print("### 1/4 - LIMPAR ###")
        executar("limpar", part, gs, targets)
        print(); print("### 2/4 - CONVERTER PARA PDF/A ###")
        executar("pdfa", part, gs, targets)
        if _contar(targets, (".dwfx",)):
            print(); print("### 2b - CORRIGIR UNIDADES DOS DWFx ###")
            corrigir_dwfx(targets, perguntar=False)
        print(); print("### 3/4 - ASSINAR ###")
        r = _assinar_tudo(targets, cfg, part, gs)
        print(); print("### 4/4 - VERIFICAR ###")
        modo_verificar(targets)
        return r

    return executar(mode, part, gs, targets)

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Uso: pdf_ferramentas.py <modo 1-7> <part> <gs_exe> [alvo ...]"); sys.exit(1)
    if str(sys.argv[1]).strip() == "7":
        sys.exit(main("7", 2, "", []))
    if len(sys.argv) < 5:
        print("Uso: pdf_ferramentas.py <modo 1-7> <part> <gs_exe> <alvo> [alvo2 ...]"); sys.exit(1)
    _part = int(sys.argv[2]) if str(sys.argv[2]).strip() in ("1", "2", "3") else 2
    _gs = sys.argv[3] if str(sys.argv[3]).strip() else "gs"
    sys.exit(main(sys.argv[1], _part, _gs, sys.argv[4:]))
