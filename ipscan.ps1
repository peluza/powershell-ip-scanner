# --- Sección Interactiva para obtener datos del usuario ---

# 1. Preguntar por el rango completo en una sola línea
$fullRangeInput = Read-Host "Por favor, introduce la red y el rango a escanear (ej. 192.168.1.1-254)"

# Validar y procesar la entrada completa
try {
    # Encontrar la posición del último punto para separar la base del rango
    $lastDotIndex = $fullRangeInput.LastIndexOf('.')
    
    # Si no hay un punto, el formato es inválido
    if ($lastDotIndex -eq -1) {
        # Lanza una excepción personalizada para que el bloque catch la maneje
        throw "El formato debe contener una IP base y un rango, separados por un punto."
    }

    # Extraer la IP base (todo lo que está antes del último punto)
    $baseIP = $fullRangeInput.Substring(0, $lastDotIndex)

    # Extraer la parte del rango (todo lo que está después del último punto)
    $rangePart = $fullRangeInput.Substring($lastDotIndex + 1)

    # Dividir la parte del rango por el guion para obtener el inicio y el fin
    $start, $end = $rangePart.Split('-').Trim()
    
    # Convertir a enteros y crear el rango numérico
    $ipRange = [int]$start..[int]$end

    # Validar que el inicio no sea mayor que el fin
    if ([int]$start -gt [int]$end) {
        throw "El número de inicio del rango no puede ser mayor que el número final."
    }
} catch {
    # Captura cualquier error ocurrido durante el procesamiento de la entrada
    Write-Host "`nEl formato de entrada es incorrecto. Debe ser como '192.168.1.1-254'." -ForegroundColor Red
    Write-Host "Error específico: $($_.Exception.Message)" -ForegroundColor Yellow
    exit
}

# --- Fin de la Sección Interactiva ---


Write-Host "`nIniciando escaneo en la red $baseIP.0/24 para el rango $($ipRange[0])-$($ipRange[-1])..." -ForegroundColor Green

# Hacemos un bucle por cada número en el rango de IPs.
# Se eliminó "-Parallel" para compatibilidad con versiones antiguas de PowerShell.
$activeHosts = $ipRange | ForEach-Object {
    # Construimos la dirección IP completa
    $ip = "$baseIP.$_"
    Write-Host "Escaneando $ip..." -NoNewline
    
    # Usamos Test-Connection (ping) para ver si el equipo está activo.
    # Se eliminó "-TimeoutSeconds 1" para máxima compatibilidad.
    if (Test-Connection -ComputerName $ip -Count 1 -Quiet) {
        Write-Host " Activo." -ForegroundColor Green
        # Si el equipo responde, intentamos obtener más detalles.
        
        # 1. Obtener el Nombre del Equipo (Hostname)
        try {
            # Intentamos resolver el nombre DNS a partir de la IP
            $hostname = ([System.Net.Dns]::GetHostEntry($ip).HostName)
        } catch {
            # Si no se puede resolver, lo marcamos como tal
            $hostname = "No resuelto"
        }
        
        # 2. Obtener la Dirección MAC de la tabla ARP del sistema
        # El ping anterior ayuda a que la MAC aparezca en la tabla.
        $neighbor = Get-NetNeighbor -IPAddress $ip -ErrorAction SilentlyContinue
        $macAddress = if ($neighbor) { 
            # Damos formato estándar a la MAC (XX:XX:XX:XX:XX:XX)
            $neighbor.LinkLayerAddress.ToUpper().Replace("-",":") 
        } else { 
            "No encontrada" 
        }

        # Creamos un objeto con toda la información recopilada
        [pscustomobject]@{
            IP         = $ip
            MAC        = $macAddress
            HostName   = $hostname
            Estado     = "Activo"
        }
    } else {
        # Imprime un punto para mostrar progreso en las IPs que no responden
        Write-Host "." -NoNewline
    }
}

# Si se encontraron equipos, los procesamos.
if ($activeHosts) {
    Write-Host "`n`n¡Escaneo completado! Se encontraron los siguientes equipos:" -ForegroundColor Green
    
    # Imprime los resultados en una tabla en la consola
    $activeHosts | Sort-Object { [version]($_.IP) } | Format-Table -AutoSize
    
    # Define el nombre del archivo CSV con la fecha y hora actual
    $fileName = "Resultados_Scan_$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss').csv"
    
    # Guarda los resultados en el archivo CSV
    $activeHosts | Sort-Object { [version]($_.IP) } | Export-Csv -Path $fileName -NoTypeInformation -Encoding UTF8
    
    Write-Host "`nLos resultados también han sido guardados en el archivo: $fileName" -ForegroundColor Cyan
} else {
    Write-Host "`n`nEscaneo completado. No se encontraron equipos activos en la red." -ForegroundColor Yellow
}

