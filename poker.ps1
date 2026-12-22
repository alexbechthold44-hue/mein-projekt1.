# ============================================================
#  Texas Hold'em Poker - Du gegen den Computer
#  Start:  powershell -ExecutionPolicy Bypass -File .\poker.ps1
# ============================================================

param([switch]$Symbole)   # -Symbole zeigt echte Kartensymbole (nur bei passender Schrift)
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$StartChips = 1000
$SmallBlind = 10
$BigBlind   = 20
$SimRunden  = 150     # Rechenaufwand des Computers (mehr = klueger, aber langsamer)

if ($Symbole) { $Suits = @(' ' + [char]0x2660, ' ' + [char]0x2665, ' ' + [char]0x2666, ' ' + [char]0x2663) }
else           { $Suits = @(' Pik', ' Herz', ' Karo', ' Kreuz') }
$RankNames = @{2='2';3='3';4='4';5='5';6='6';7='7';8='8';9='9';10='10';11='B';12='D';13='K';14='A'}
$HandNames = @('Hoechste Karte','Ein Paar','Zwei Paare','Drilling','Strasse','Flush','Full House','Vierling','Straight Flush')
$Names     = @('Du','Computer')
$Rng       = [System.Random]::new()

# Alle 21 Moeglichkeiten, 5 aus 7 Karten zu waehlen
$Combos = [System.Collections.Generic.List[int[]]]::new()
for ($i1 = 0; $i1 -lt 7; $i1++) { for ($i2 = $i1+1; $i2 -lt 7; $i2++) { for ($i3 = $i2+1; $i3 -lt 7; $i3++) {
  for ($i4 = $i3+1; $i4 -lt 7; $i4++) { for ($i5 = $i4+1; $i5 -lt 7; $i5++) {
    $Combos.Add([int[]]@($i1,$i2,$i3,$i4,$i5)) } } } } }

# ---------- Karten ----------
function Get-Rank([int]$c) { return [int][math]::Floor($c / 4) + 2 }

function Write-Cards($cards, [switch]$Hidden) {
  if ($Hidden) { Write-Host ' [verdeckt] [verdeckt]' -ForegroundColor DarkGray; return }
  if ($cards.Count -eq 0) { Write-Host ' -' ; return }
  foreach ($c in $cards) {
    $s = $c % 4
    $col = if ($s -eq 1 -or $s -eq 2) { 'Red' } else { 'White' }
    Write-Host (' [{0}{1}]' -f $RankNames[(Get-Rank $c)], $Suits[$s]) -ForegroundColor $col -NoNewline
  }
  Write-Host ''
}

function Draw-Card {
  $c = $script:Deck[0]; $script:Deck.RemoveAt(0); return $c
}

# ---------- Handbewertung ----------
function Get-FiveScore($c) {
  $r = [int[]]::new(5); $flush = $true; $s0 = $c[0] % 4
  for ($i = 0; $i -lt 5; $i++) {
    $r[$i] = [int][math]::Floor($c[$i] / 4) + 2
    if (($c[$i] % 4) -ne $s0) { $flush = $false }
  }
  [Array]::Sort($r); [Array]::Reverse($r)
  $cnt = @{}
  foreach ($x in $r) { $cnt[$x] = 1 + [int]$cnt[$x] }
  $keys = [System.Collections.Generic.List[int]]::new()
  foreach ($k in $cnt.Keys) { $keys.Add($cnt[$k] * 100 + $k) }
  $keys.Sort(); $keys.Reverse()

  $straight = 0
  if ($keys.Count -eq 5) {
    if ($r[0] - $r[4] -eq 4) { $straight = $r[0] }
    elseif ($r[0] -eq 14 -and $r[1] -eq 5) { $straight = 5 }   # A-2-3-4-5
  }
  $c0 = [int][math]::Floor($keys[0] / 100)
  $c1 = if ($keys.Count -gt 1) { [int][math]::Floor($keys[1] / 100) } else { 0 }

  $tb = $null
  if     ($straight -and $flush)      { $cat = 8; $tb = @($straight) }
  elseif ($c0 -eq 4)                  { $cat = 7 }
  elseif ($c0 -eq 3 -and $c1 -eq 2)   { $cat = 6 }
  elseif ($flush)                     { $cat = 5 }
  elseif ($straight)                  { $cat = 4; $tb = @($straight) }
  elseif ($c0 -eq 3)                  { $cat = 3 }
  elseif ($c0 -eq 2 -and $c1 -eq 2)   { $cat = 2 }
  elseif ($c0 -eq 2)                  { $cat = 1 }
  else                                { $cat = 0 }
  if ($null -eq $tb) { $tb = @(foreach ($k in $keys) { $k % 100 }) }

  $score = $cat
  for ($i = 0; $i -lt 5; $i++) {
    $t = if ($i -lt $tb.Count) { $tb[$i] } else { 0 }
    $score = $score * 15 + $t
  }
  return $score
}

function Get-BestScore($cards) {
  $best = -1; $five = [int[]]::new(5)
  foreach ($cb in $Combos) {
    for ($i = 0; $i -lt 5; $i++) { $five[$i] = $cards[$cb[$i]] }
    $s = Get-FiveScore $five
    if ($s -gt $best) { $best = $s }
  }
  return $best
}

function Get-HandName([int]$score) {
  $cat = [int][math]::Floor($score / 759375)
  if ($cat -eq 8 -and [math]::Floor(($score % 759375) / 50625) -eq 14) { return 'Royal Flush' }
  return $HandNames[$cat]
}

# Gewinnchance per Simulation (fuer den Computer)
function Get-Equity($hole, $board) {
  $known = @{}
  foreach ($c in $hole)  { $known[$c] = 1 }
  foreach ($c in $board) { $known[$c] = 1 }
  $rest = [System.Collections.Generic.List[int]]::new()
  for ($c = 0; $c -lt 52; $c++) { if (-not $known.ContainsKey($c)) { $rest.Add($c) } }
  $arr = $rest.ToArray(); $n = $arr.Length
  $bc = $board.Count; $need = 5 - $bc
  $win = 0.0
  $mine = [int[]]::new(7); $opp = [int[]]::new(7)
  for ($it = 0; $it -lt $SimRunden; $it++) {
    for ($i = 0; $i -lt $need + 2; $i++) {
      $j = $Rng.Next($i, $n); $t = $arr[$i]; $arr[$i] = $arr[$j]; $arr[$j] = $t
    }
    for ($i = 0; $i -lt $bc;   $i++) { $mine[$i] = $board[$i]; $opp[$i] = $board[$i] }
    for ($i = 0; $i -lt $need; $i++) { $mine[$bc+$i] = $arr[$i]; $opp[$bc+$i] = $arr[$i] }
    $mine[5] = $hole[0]; $mine[6] = $hole[1]
    $opp[5]  = $arr[$need]; $opp[6] = $arr[$need+1]
    $s1 = Get-BestScore $mine; $s2 = Get-BestScore $opp
    if ($s1 -gt $s2) { $win += 1 } elseif ($s1 -eq $s2) { $win += 0.5 }
  }
  return $win / $SimRunden
}

# ---------- Setzen ----------
function Put-Chips([int]$p, [int]$amount) {
  $amount = [math]::Min($amount, $script:Stack[$p])
  $script:Stack[$p] -= $amount
  $script:Bet[$p]   += $amount
  $script:Pot       += $amount
  return $amount
}

function Show-Table([switch]$Reveal) {
  Write-Host ''
  Write-Host ('=' * 44) -ForegroundColor DarkGreen
  Write-Host ("  Pot: {0}" -f $script:Pot) -ForegroundColor Yellow
  Write-Host ("  Computer (Chips: {0}):" -f $script:Stack[1]) -NoNewline
  if ($Reveal) { Write-Cards $script:Hole[1] } else { Write-Cards -Hidden }
  Write-Host '  Tisch:' -NoNewline; Write-Cards $script:Board
  Write-Host ("  Du       (Chips: {0}):" -f $script:Stack[0]) -NoNewline; Write-Cards $script:Hole[0]
  Write-Host ('=' * 44) -ForegroundColor DarkGreen
}

function Read-Number([string]$prompt, [int]$min, [int]$max) {
  while ($true) {
    $in = Read-Host $prompt
    $v = 0
    if ([int]::TryParse($in, [ref]$v) -and $v -ge $min -and $v -le $max) { return $v }
    Write-Host "  Bitte eine Zahl zwischen $min und $max eingeben." -ForegroundColor DarkYellow
  }
}

# Gibt zurueck: @('fold'|'call'|'raise', erhoehung)
function Get-PlayerAction([int]$toCall, [int]$minRaise, [int]$maxRaise) {
  $canRaise = $maxRaise -gt 0
  while ($true) {
    if ($toCall -eq 0) {
      $opts = '[c] Checken'
      if ($canRaise) { $opts += '   [s] Setzen   [a] All-in' }
    } else {
      $callAmt = [math]::Min($toCall, $script:Stack[0])
      $opts = "[f] Folden   [c] Mitgehen ($callAmt)"
      if ($canRaise) { $opts += '   [e] Erhoehen   [a] All-in' }
    }
    $in = (Read-Host "  $opts").Trim().ToLower()
    switch ($in) {
      'f' { if ($toCall -gt 0) { return @('fold', 0) } }
      'c' { return @('call', 0) }
      { $_ -in 's','e' } {
        if ($canRaise) {
          $low = [math]::Min($minRaise, $maxRaise)
          $amt = Read-Number "  Um wie viel? ($low - $maxRaise)" $low $maxRaise
          return @('raise', $amt)
        }
      }
      'a' { if ($canRaise) { return @('raise', $maxRaise) } }
      'q' { Write-Host 'Bis zum naechsten Mal!'; exit }
    }
    Write-Host '  Ungueltige Eingabe.' -ForegroundColor DarkYellow
  }
}

function Get-BotAction([int]$toCall, [int]$minRaise, [int]$maxRaise) {
  Write-Host '  Computer ueberlegt ...' -ForegroundColor DarkGray
  $eq = Get-Equity $script:Hole[1] $script:Board
  $roll = $Rng.NextDouble()
  $canRaise = $maxRaise -gt 0
  $potSize = [math]::Max($script:Pot, $BigBlind)
  $low = [math]::Min($minRaise, $maxRaise)

  if ($canRaise -and ($eq -gt 0.8 -or ($eq -gt 0.65 -and $roll -lt 0.6))) {
    $size = if ($eq -gt 0.8) { $potSize } else { [int]($potSize / 2) }
    return @('raise', [math]::Max($low, [math]::Min($size, $maxRaise)))
  }
  if ($toCall -eq 0) {
    if ($canRaise -and $roll -lt 0.12) { return @('raise', [math]::Max($low, [math]::Min([int]($potSize / 2), $maxRaise))) }  # Bluff
    return @('call', 0)
  }
  $potOdds = $toCall / ($script:Pot + $toCall)
  if ($eq -ge $potOdds + 0.05 -or $roll -lt 0.07) { return @('call', 0) }
  return @('fold', 0)
}

function Needs-Action([int]$i, $acted) {
  $max = [math]::Max($script:Bet[0], $script:Bet[1])
  return ($script:Stack[$i] -gt 0) -and (($script:Bet[$i] -lt $max) -or (-not $acted[$i] -and $script:Stack[1-$i] -gt 0))
}

function Invoke-BettingRound([int]$first) {
  $acted = @($false, $false)
  $p = $first
  while ((Needs-Action 0 $acted) -or (Needs-Action 1 $acted)) {
    if (Needs-Action $p $acted) {
      $o = 1 - $p
      $toCall   = $script:Bet[$o] - $script:Bet[$p]
      $maxRaise = [math]::Min($script:Stack[$p] - $toCall, $script:Stack[$o])
      if ($maxRaise -lt 0) { $maxRaise = 0 }
      if ($p -eq 0) { $act = Get-PlayerAction $toCall $BigBlind $maxRaise }
      else          { $act = Get-BotAction    $toCall $BigBlind $maxRaise }
      $acted[$p] = $true
      $who = $Names[$p]
      switch ($act[0]) {
        'fold'  { Write-Host "  ${who}: Fold." -ForegroundColor Cyan; $script:Folder = $p; return }
        'call'  {
          if ($toCall -eq 0) { Write-Host "  ${who}: Check." -ForegroundColor Cyan }
          else { $paid = Put-Chips $p $toCall; Write-Host "  ${who}: Mitgehen ($paid)." -ForegroundColor Cyan }
        }
        'raise' {
          Put-Chips $p ($toCall + $act[1]) | Out-Null
          $txt = if ($toCall -eq 0) { "Setzt $($act[1])" } else { "Erhoeht um $($act[1])" }
          if ($script:Stack[$p] -eq 0) { $txt += ' (All-in!)' }
          Write-Host "  ${who}: $txt." -ForegroundColor Cyan
        }
      }
    }
    $p = 1 - $p
  }
}

# Nicht gedeckte Einsaetze zurueckgeben
function Settle-Street {
  if ($script:Bet[0] -ne $script:Bet[1]) {
    $hi = if ($script:Bet[0] -gt $script:Bet[1]) { 0 } else { 1 }
    $d = $script:Bet[$hi] - $script:Bet[1-$hi]
    $script:Stack[$hi] += $d; $script:Pot -= $d
  }
  $script:Bet = @(0, 0)
}

# ---------- Eine Hand ----------
function Play-Hand {
  $script:Deck   = [System.Collections.ArrayList]@(0..51 | Get-Random -Count 52)
  $script:Board  = [System.Collections.Generic.List[int]]::new()
  $script:Hole   = @(@((Draw-Card), (Draw-Card)), @((Draw-Card), (Draw-Card)))
  $script:Bet    = @(0, 0)
  $script:Pot    = 0
  $script:Folder = -1

  $d = $script:Dealer
  Write-Host ''
  Write-Host ("######## Neue Hand - Dealer: {0} ########" -f $Names[$d]) -ForegroundColor Green
  Put-Chips $d $SmallBlind | Out-Null
  Put-Chips (1-$d) $BigBlind | Out-Null
  Write-Host ("  Blinds: {0} zahlt {1}, {2} zahlt {3}." -f $Names[$d], $SmallBlind, $Names[1-$d], $BigBlind)
  Show-Table
  Invoke-BettingRound $d
  Settle-Street

  foreach ($street in @(@('Flop', 3), @('Turn', 1), @('River', 1))) {
    if ($script:Folder -ge 0) { break }
    for ($i = 0; $i -lt $street[1]; $i++) { $script:Board.Add((Draw-Card)) }
    Write-Host ''
    Write-Host "  --- $($street[0]) ---" -ForegroundColor Magenta
    Show-Table
    if ($script:Stack[0] -gt 0 -and $script:Stack[1] -gt 0) {
      Invoke-BettingRound (1 - $d)
      Settle-Street
    }
  }

  if ($script:Folder -ge 0) {
    $w = 1 - $script:Folder
    Write-Host ("  {0} gewinnt den Pot von {1}." -f $Names[$w], $script:Pot) -ForegroundColor Yellow
    $script:Stack[$w] += $script:Pot
  } else {
    Write-Host ''
    Write-Host '  --- Showdown ---' -ForegroundColor Magenta
    Show-Table -Reveal
    $s = @(0, 0)
    foreach ($i in 0, 1) {
      $s[$i] = Get-BestScore (@($script:Hole[$i]) + @($script:Board))
      Write-Host ("  {0}: {1}" -f $Names[$i], (Get-HandName $s[$i]))
    }
    if ($s[0] -eq $s[1]) {
      $half = [int][math]::Floor($script:Pot / 2)
      $script:Stack[0] += $half; $script:Stack[1] += $script:Pot - $half
      Write-Host '  Unentschieden - der Pot wird geteilt.' -ForegroundColor Yellow
    } else {
      $w = if ($s[0] -gt $s[1]) { 0 } else { 1 }
      $script:Stack[$w] += $script:Pot
      Write-Host ("  {0} gewinnt den Pot von {1}!" -f $Names[$w], $script:Pot) -ForegroundColor Yellow
    }
  }
  $script:Pot = 0
  $script:Dealer = 1 - $script:Dealer
}

# ---------- Spiel ----------
$Stack  = @($StartChips, $StartChips)
$Dealer = 0
Write-Host ''
Write-Host "  TEXAS HOLD'EM - Du gegen den Computer" -ForegroundColor Green
Write-Host "  Jeder startet mit $StartChips Chips. Blinds: $SmallBlind / $BigBlind."
Write-Host '  Karten: B = Bube, D = Dame, K = Koenig, A = Ass.  [q] beendet jederzeit.'

while ($Stack[0] -gt 0 -and $Stack[1] -gt 0) {
  Play-Hand
  Write-Host ("  Chips - Du: {0}   Computer: {1}" -f $Stack[0], $Stack[1]) -ForegroundColor Yellow
  if ($Stack[0] -gt 0 -and $Stack[1] -gt 0) {
    $in = Read-Host '  [Enter] naechste Hand, [q] beenden'
    if ($in.Trim().ToLower() -eq 'q') { break }
  }
}
if ($Stack[1] -le 0) { Write-Host '  Glueckwunsch - du hast alle Chips gewonnen!' -ForegroundColor Green }
elseif ($Stack[0] -le 0) { Write-Host '  Der Computer hat gewonnen. Nochmal?' -ForegroundColor Red }
Write-Host ("  Endstand - Du: {0}   Computer: {1}" -f $Stack[0], $Stack[1])
