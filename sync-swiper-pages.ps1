# Sincroniza los slides desde movies.json y enriquece cada entrada con su página HTML.
# No modifica HTML ni movies.json; crea un respaldo antes de reemplazar swiper-data.json.

$ErrorActionPreference = 'Stop'

$ROOT = $PSScriptRoot
$WWW = Join-Path $ROOT 'www'
$JSON = Join-Path $WWW 'swiper-data.json'
$CATALOG = Join-Path $WWW 'movies.json'

function ConvertTo-NormalizedRoute {
    param([string]$Ruta)

    if ([string]::IsNullOrWhiteSpace($Ruta)) { return '' }
    $rutaNormalizada = $Ruta.Replace('\', '/').Trim()
    $rutaNormalizada = $rutaNormalizada -replace '^\./', ''
    return $rutaNormalizada.TrimEnd('/').ToLowerInvariant()
}

function Get-HtmlField {
    param(
        [string]$Contenido,
        [string]$Patron
    )

    if ($Contenido -match $Patron) {
        return [System.Net.WebUtility]::HtmlDecode($matches[1].Trim())
    }
    return ''
}

function Get-Poster {
    param([string]$Contenido)
    return Get-HtmlField $Contenido '(?is)\.cover\s*\{.*?background\s*:\s*.*?url\(\s*["'']([^"'']+)["'']\s*\)'
}

function Get-Backdrop {
    param([string]$Contenido)
    return Get-HtmlField $Contenido '(?is)\.cover-landscape\s*\{.*?background\s*:\s*.*?url\(\s*["'']([^"'']+)["'']\s*\)'
}

function Get-Logo {
    param([string]$Contenido)

    if ($Contenido -match '(?is)<div[^>]*class\s*=\s*["''][^"'']*\bcover-content\b[^"'']*["''][^>]*>(.*?)</div>') {
        $coverContent = $matches[1]
        if ($coverContent -match '(?is)<img[^>]*class\s*=\s*["''][^"'']*\blogo\b[^"'']*["''][^>]*src\s*=\s*["'']([^"'']+)["'']') {
            return [System.Net.WebUtility]::HtmlDecode($matches[1].Trim())
        }
        if ($coverContent -match '(?is)<img[^>]*src\s*=\s*["'']([^"'']+)["''][^>]*class\s*=\s*["''][^"'']*\blogo\b[^"'']*["'']') {
            return [System.Net.WebUtility]::HtmlDecode($matches[1].Trim())
        }
    }
    return ''
}

function Get-Description {
    param([string]$Contenido)

    if ($Contenido -match '(?is)<div[^>]*class\s*=\s*["''][^"'']*\bdescription\b[^"'']*["''][^>]*>\s*(.*?)\s*</div>') {
        $texto = $matches[1] -replace '<[^>]+>', ' '
        $texto = [System.Net.WebUtility]::HtmlDecode($texto) -replace '\s+', ' '
        return $texto.Trim()
    }
    return ''
}

function Get-Meta {
    param([string]$Contenido)

    if ($Contenido -match '(?is)<div[^>]*class\s*=\s*["''][^"'']*\bmeta\b[^"'']*["''][^>]*>\s*(.*?)\s*</div>') {
        $texto = $matches[1]
        $texto = $texto -replace '(?is)<span[^>]*class\s*=\s*["''][^"'']*\bbadge-estreno\b[^"'']*["''][^>]*>.*?</span>', ''
        $texto = $texto -replace '<[^>]+>', ' '
        $texto = [System.Net.WebUtility]::HtmlDecode($texto)
        $texto = $texto -replace '[\u00A0\u2007\u202F]', ' '
        $texto = $texto -replace '\s+', ' '
        return $texto.Trim()
    }
    return ''
}

function Test-PremiereBadge {
    param([string]$Contenido)
    return ($Contenido -match '(?is)class\s*=\s*["''][^"'']*\bbadge-estreno\b[^"'']*["'']')
}

function Get-ShuffledList {
    param([object[]]$Elementos)

    $resultado = @($Elementos)
    for ($i = $resultado.Count - 1; $i -gt 0; $i--) {
        $j = Get-Random -Minimum 0 -Maximum ($i + 1)
        $temporal = $resultado[$i]
        $resultado[$i] = $resultado[$j]
        $resultado[$j] = $temporal
    }
    return $resultado
}

function Get-FeaturedSlides {
    param(
        [object[]]$Elementos,
        [int]$Cantidad,
        [int]$IndiceConjunto
    )

    if ($Cantidad -le 0 -or $Elementos.Count -eq 0) { return }

    $estrenos = @($Elementos | Where-Object { $_.estreno -eq $true })
    $normales = @($Elementos | Where-Object { $_.estreno -ne $true })
    $seleccion = @()

    # Si hay estrenos, cada conjunto recibe al menos uno para que la rotación
    # normal entre conjuntos no quede bloqueada por un único estreno.
    if ($estrenos.Count -gt 0) {
        $seleccion += $estrenos[$IndiceConjunto % $estrenos.Count]
    }

    $espaciosNormales = $Cantidad - $seleccion.Count
    if ($espaciosNormales -gt 0 -and $normales.Count -gt 0) {
        $inicio = ($IndiceConjunto * $espaciosNormales) % $normales.Count
        for ($i = 0; $i -lt $espaciosNormales; $i++) {
            $seleccion += $normales[($inicio + $i) % $normales.Count]
        }
    }

    return $seleccion
}

function Get-RequiredSetCount {
    param(
        [object[]]$Elementos,
        [int]$SlidesPorConjunto = 6
    )

    $estrenos = @($Elementos | Where-Object { $_.estreno -eq $true })
    $normales = @($Elementos | Where-Object { $_.estreno -ne $true })
    $espaciosNormales = $SlidesPorConjunto - [Math]::Min(1, $estrenos.Count)
    $conjuntosParaNormales = if ($normales.Count -gt 0) {
        [Math]::Ceiling($normales.Count / [double]$espaciosNormales)
    } else {
        0
    }

    return [int][Math]::Max($estrenos.Count, $conjuntosParaNormales)
}

foreach ($ruta in @($CATALOG, $JSON)) {
    if (-not (Test-Path $ruta -PathType Leaf)) {
        throw "No se encontró el archivo requerido: $ruta"
    }
}

try {
    $catalogo = Get-Content $CATALOG -Raw -Encoding UTF8 | ConvertFrom-Json
    $datosAnteriores = Get-Content $JSON -Raw -Encoding UTF8 | ConvertFrom-Json
}
catch {
    throw "No se pudo leer movies.json o swiper-data.json: $($_.Exception.Message)"
}

if ($catalogo -isnot [System.Collections.IEnumerable] -or $catalogo -is [string]) {
    throw 'movies.json debe contener una lista de elementos.'
}

$setsAnteriores = $datosAnteriores
$itemsAnteriores = $null
if ($datosAnteriores.PSObject.Properties.Name -contains 'conjuntos') {
    $setsAnteriores = $datosAnteriores.conjuntos
    $itemsAnteriores = $datosAnteriores.items
}

$logoClasses = @{}
foreach ($conjuntoAnterior in $setsAnteriores.PSObject.Properties) {
    foreach ($seccionAnterior in $conjuntoAnterior.Value.PSObject.Properties) {
        foreach ($referenciaAnterior in @($seccionAnterior.Value)) {
            $slideAnterior = $referenciaAnterior
            if ($referenciaAnterior -is [string] -and $itemsAnteriores) {
                $slideAnterior = $itemsAnteriores.PSObject.Properties[$referenciaAnterior].Value
            }
            if ($slideAnterior -and $slideAnterior.archivo -and $slideAnterior.logoClass) {
                $logoClasses[(ConvertTo-NormalizedRoute ([string]$slideAnterior.archivo))] = [string]$slideAnterior.logoClass
            }
        }
    }
}

$peliculas = [System.Collections.Generic.List[object]]::new()
$series = [System.Collections.Generic.List[object]]::new()
$anime = [System.Collections.Generic.List[object]]::new()
$familia = [System.Collections.Generic.List[object]]::new()
$doramas = [System.Collections.Generic.List[object]]::new()
$vistos = @{}
$paginasAusentes = 0
$sinPoster = 0
$excluidosPorTipo = 0
$duplicados = 0
$procesados = 0
$estrenos = 0

foreach ($entrada in $catalogo) {
    if ($null -eq $entrada) { continue }
    $tipoCatalogo = ([string]$entrada.type).Trim().ToLowerInvariant()
    if ($tipoCatalogo -notin @('movie', 'series', 'anime', 'tv')) {
        $excluidosPorTipo++
        continue
    }

    $titulo = [string]$entrada.title
    $enlaceOriginal = [string]$entrada.link
    if ([string]::IsNullOrWhiteSpace($titulo) -or [string]::IsNullOrWhiteSpace($enlaceOriginal)) {
        $paginasAusentes++
        continue
    }

    $enlace = ($enlaceOriginal -split '[?#]', 2)[0]
    try { $rutaDecodificada = [Uri]::UnescapeDataString($enlace.Replace('/', '\')) }
    catch { $rutaDecodificada = $enlace.Replace('/', '\') }
    $rutaHtml = [System.IO.Path]::GetFullPath((Join-Path $WWW $rutaDecodificada))
    $prefijoWeb = [System.IO.Path]::GetFullPath($WWW).TrimEnd('\') + '\'

    if (-not $rutaHtml.StartsWith($prefijoWeb, [System.StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-Path $rutaHtml -PathType Leaf)) {
        $paginasAusentes++
        continue
    }

    $claveRuta = ConvertTo-NormalizedRoute $enlace
    if ($vistos.ContainsKey($claveRuta)) {
        $duplicados++
        continue
    }
    $vistos[$claveRuta] = $true

    try { $html = Get-Content $rutaHtml -Raw -Encoding UTF8 }
    catch {
        $paginasAusentes++
        continue
    }
    if ([string]::IsNullOrWhiteSpace($html)) {
        $paginasAusentes++
        continue
    }

    $poster = Get-Poster $html
    if ([string]::IsNullOrWhiteSpace($poster)) { $poster = [string]$entrada.poster }
    if ([string]::IsNullOrWhiteSpace($poster)) {
        $sinPoster++
        continue
    }

    $tipoSwiper = if ($tipoCatalogo -eq 'movie') { 'movie' } else { 'series' }
    $item = [ordered]@{
        tipo = $tipoSwiper
        titulo = $titulo
        archivo = $enlace
        poster = $poster
    }

    $backdrop = Get-Backdrop $html
    $logo = Get-Logo $html
    $meta = Get-Meta $html
    $descripcion = Get-Description $html
    if ([string]::IsNullOrWhiteSpace($meta)) { $meta = [string]$entrada.details }
    if (-not [string]::IsNullOrWhiteSpace($backdrop)) { $item.backdrop = $backdrop }
    if (-not [string]::IsNullOrWhiteSpace($logo)) { $item.logo = $logo }
    if (-not [string]::IsNullOrWhiteSpace($meta)) { $item.meta = $meta }
    if (-not [string]::IsNullOrWhiteSpace($descripcion)) { $item.descripcion = $descripcion }

    $logoClass = $logoClasses[$claveRuta]
    if (-not [string]::IsNullOrWhiteSpace($logoClass)) { $item.logoClass = $logoClass }

    if (Test-PremiereBadge $html) {
        $item.estreno = $true
        $estrenos++
    }

    $slide = [pscustomobject]$item
    $generos = @($entrada.genres | ForEach-Object { ([string]$_).Trim().ToLowerInvariant() })
    $esAnime = $tipoCatalogo -eq 'anime' -or $generos -contains 'anime' -or $enlace -match '(?i)^anime[/\\]'
    $esDorama = $enlace -match '(?i)^doramas?[/\\]'
    $esFamilia = $generos -contains 'familia'

    if ($tipoCatalogo -eq 'movie') { $peliculas.Add($slide) }
    elseif (-not $esAnime -and -not $esDorama) { $series.Add($slide) }
    if ($esAnime) { $anime.Add($slide) }
    if ($esFamilia) { $familia.Add($slide) }
    if ($esDorama) { $doramas.Add($slide) }
    $procesados++
}

$peliculasMezcladas = Get-ShuffledList @($peliculas.ToArray())
$seriesMezcladas = Get-ShuffledList @($series.ToArray())
$animeMezclado = Get-ShuffledList @($anime.ToArray())
$familiaMezclada = Get-ShuffledList @($familia.ToArray())
$doramasMezclados = Get-ShuffledList @($doramas.ToArray())
$inicioMezclado = Get-ShuffledList @($peliculas.ToArray() + $series.ToArray() + $anime.ToArray() + $doramas.ToArray())

$conjuntosRequeridos = @(
    (Get-RequiredSetCount $inicioMezclado 6)
    (Get-RequiredSetCount $peliculasMezcladas 6)
    (Get-RequiredSetCount $seriesMezcladas 6)
    (Get-RequiredSetCount $animeMezclado 6)
    (Get-RequiredSetCount $familiaMezclada 6)
    (Get-RequiredSetCount $doramasMezclados 6)
)
$maximoConjuntosRequerido = ($conjuntosRequeridos | Measure-Object -Maximum).Maximum
$cantidadConjuntos = [Math]::Max([int]10, [int]$maximoConjuntosRequerido)
$nuevoDatos = [ordered]@{}
for ($i = 0; $i -lt $cantidadConjuntos; $i++) {
    $nombre = "conjunto$($i + 1)"

    $nuevoDatos[$nombre] = [ordered]@{
        inicio = @(Get-FeaturedSlides $inicioMezclado 6 $i)
        series = @(Get-FeaturedSlides $seriesMezcladas 6 $i)
        peliculas = @(Get-FeaturedSlides $peliculasMezcladas 6 $i)
        hbo = @(Get-FeaturedSlides $animeMezclado 6 $i)
        documentales = @(Get-FeaturedSlides $familiaMezclada 6 $i)
        'mi-lista' = @(Get-FeaturedSlides $doramasMezclados 6 $i)
    }
}

$itemsUnicos = [ordered]@{}
$conjuntosCompactos = [ordered]@{}
foreach ($conjuntoNuevo in $nuevoDatos.GetEnumerator()) {
    $seccionesCompactas = [ordered]@{}
    foreach ($seccion in $conjuntoNuevo.Value.GetEnumerator()) {
        $referencias = [System.Collections.Generic.List[string]]::new()
        foreach ($slide in @($seccion.Value)) {
            if ($null -eq $slide -or [string]::IsNullOrWhiteSpace([string]$slide.archivo)) { continue }
            if (-not $itemsUnicos.Contains([string]$slide.archivo)) {
                $itemsUnicos[[string]$slide.archivo] = $slide
            }
            $referencias.Add([string]$slide.archivo)
        }
        $seccionesCompactas[$seccion.Key] = @($referencias.ToArray())
    }
    $conjuntosCompactos[$conjuntoNuevo.Key] = $seccionesCompactas
}

$documentoFinal = [ordered]@{
    items = $itemsUnicos
    conjuntos = $conjuntosCompactos
}

$jsonGenerado = $documentoFinal | ConvertTo-Json -Depth 30
$null = $jsonGenerado | ConvertFrom-Json

$backup = Join-Path $ROOT "swiper-data-backup-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
Copy-Item $JSON $backup -Force
[System.IO.File]::WriteAllText($JSON, $jsonGenerado, [System.Text.UTF8Encoding]::new($false))

Write-Host ''
Write-Host 'Sincronización terminada desde movies.json.' -ForegroundColor Green
Write-Host "Slides creados desde páginas existentes : $procesados"
Write-Host "Páginas ausentes o incompletas          : $paginasAusentes"
Write-Host "Entradas sin poster                     : $sinPoster"
Write-Host "Enlaces duplicados omitidos             : $duplicados"
Write-Host "Entradas ignoradas (TV/colecciones/otros): $excluidosPorTipo"
Write-Host "Estrenos detectados                     : $estrenos"
Write-Host "Conjuntos conservados                   : $cantidadConjuntos"
Write-Host "Respaldo                                : $backup"
Write-Host 'Fuente de título, tipo y link            : movies.json'
Write-Host 'Fuente principal del poster              : página HTML (poster del catálogo como respaldo)'
Write-Host 'Fuente de backdrop, logo, meta y estreno : páginas HTML'
