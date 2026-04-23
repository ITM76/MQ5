# Headging-v10 - Logging System Guide

## Pregled

Ovaj EA sada sadrži sveobuhvatan sistem logovanja koji omogućava detaljnu analizu performansi i identifikaciju uzroka drawdown-a.

## Šta je dodato

### 1. **Input parametri za logovanje**
```mql5
input bool InpEnableLogging = true;        // Detaljno logovanje u terminal
input bool InpEnableFileLogging = true;    // CSV file logovanje
```

### 2. **Metrike drawdown-a**
- **Real-time drawdown tracking**: Kontinuirano praćenje trenutnog i maksimalnog drawdown-a
- **Session statistics**: Praćenje performansi od pokretanja EA
- **Per-order tracking**: Maksimalni drawdown za svaki pojedinačni trade

### 3. **CSV File Logging**
Automatski se generiše CSV fajl sa sledećim podacima:

#### Fajl format:
`Headging_v10_Log_YYYYMMDD_HHMM.csv`

#### Kolone:
- **Timestamp**: Tačno vreme događaja
- **Event**: Tip događaja (OPEN, CLOSE, FAILED_OPEN)
- **Ticket**: Trade ID
- **Type**: BUY/SELL
- **Lots**: Veličina pozicije
- **OpenPrice**: Cena otvaranja
- **ClosePrice**: Cena zatvaranja
- **Profit**: Profit/gubitak
- **Commission**: Provizija
- **Swap**: Swap
- **Balance**: Trenutni balance
- **Equity**: Trenutni equity
- **Margin**: Korišćena margina
- **FreeMargin**: Slobodna margina
- **MarginLevel**: Nivo margine (%)
- **Drawdown**: Trenutni drawdown
- **DrawdownPercent**: Drawdown u procentima
- **MaxDrawdown**: Maksimalni session drawdown
- **Spread**: Spread u trenutku trade-a
- **MAAngle**: Ugao 8-period MA
- **MaxPrice**: Max cena (EA logika)
- **MinPrice**: Min cena (EA logika)
- **BuyOrders**: Broj otvorenih BUY pozicija
- **SellOrders**: Broj otvorenih SELL pozicija
- **BuyProfit**: Ukupan profit BUY pozicija
- **SellProfit**: Ukupan profit SELL pozicija
- **Reason**: Razlog za otvaranje/zatvaranje
- **Comment**: Dodatne informacije

### 4. **Terminal Logging**
Svaki značajan događaj se loguje sa detaljima:

#### Otvaranje pozicije:
```
BUY OPENED | Ticket: 123456 | Price: 1.08550 | Lots: 1.00 | Spread: 5 pts | 
MA Angle: 15.50° | Equity: 10500.00 | Balance: 10000.00 | Margin: 200.50% | 
Reason: iClose(1.08500) > MinPrice(1.08450) + 30pts
```

#### Zatvaranje pozicije:
```
BUY CLOSED | Ticket: 123456 | Volume: 1.00 | OpenPrice: 1.08550 | 
ClosePrice: 1.08650 | Profit: 100.00 | Commission: -7.00 | Swap: 0.00 | 
Reason: MaxBuyProfit(150.00) > 50
```

#### Drawdown upozorenja:
```
!!! WARNING: High Drawdown Detected: 12.50% !!!
```

### 5. **Session Statistics**
Pri zatvaranju EA-a, ispisuje se detaljna statistika:

```
==================== SESSION STATISTICS ====================
Session Duration: 4.5 hours
Start Balance: 10000.00
Current Balance: 10250.00
Net P/L: 250.00
-----------------------------------------------------------
Total Trades: 45
Winning Trades: 28
Losing Trades: 17
Win Rate: 62.22%
Total Profit: 850.00
Total Loss: -600.00
Largest Win: 120.00
Largest Loss: -85.00
Average Win: 30.36
Average Loss: -35.29
Profit Factor: 1.42
-----------------------------------------------------------
Max Drawdown: 450.00 (4.50%)
Current Drawdown: 125.00 (1.25%)
===========================================================
```

## Kako koristiti za smanjenje drawdown-a

### 1. **Analiza CSV fajla**
Otvori CSV fajl u Excel/Google Sheets i:
- **Filtriraj trade-ove sa velikim gubicima**: Pogledaj "Profit" kolonu
- **Identifikuj uslove**: Proveri Spread, MAAngle, i Reason pri gubitcima
- **Proveri vrijeme**: Identifikuj da li gubici nastaju u određeno vrijeme dana

### 2. **Traži obrasce**
- **Visok Spread**: Ako mnogo gubitaka ima spread > 10 pts, možda treba povećati spread filter
- **MA Angle**: Ako gubici nastaju pri određenom uglu MA (npr. > 45°), možda se treba kloniti trgovanja pri visokom momentum-u
- **Drawdown Percent**: Proveri pri kom % drawdown-a nastaju najveći gubici

### 3. **Optimizuj ulazne uslove**
Na osnovu analize:
- **Dodaj spread filter**: Ako vidis da trade-ovi sa spread > X imaju lošu win rate
- **Dodaj MA angle filter**: Ako ekstremni uglovi dovode do gubitaka
- **Prilagodi profit target**: Ako vidis da pozicije često ide u profit pa se vrate u gubitak

### 4. **Prati metrike u realnom vremenu**
Na chart-u sada vidiš:
```
==== DRAWDOWN METRICS ====
Current DD: 125.50 (1.26%)
Max DD: 450.00 (4.50%)
Peak Equity: 10500.00
```

Ako **Current DD** prelazi 5-10%, razmisli o:
- Zatvaranju svih pozicija
- Smanjenju lot size
- Pauzi u trgovanju

### 5. **Analiza razloga**
Svaki trade ima "Reason" polje koje pokazuje zašto je otvoren/zatvoren:
- `"iClose(1.08500) > MinPrice(1.08450) + 30pts"` - Entry reason
- `"MaxBuyProfit(150.00) > 50"` - Exit reason

Analiziraj koji razlozi dovode do najboljih/najgorih rezultata.

## Preporuke za smanjenje drawdown-a

### Immediate Actions:
1. **Omogući logging**: Ostavi `InpEnableLogging = true` i `InpEnableFileLogging = true`
2. **Testiraj 1-2 dana**: Skupi podatke
3. **Analiziraj CSV**: Identifikuj problematične trade-ove

### Medium Term:
1. **Dodaj spread kontrolu**: Možda uvesti max spread limit
2. **Time filter**: Ako vidiš da određeno vrijeme ima loše rezultate
3. **Volatility filter**: Izbegavaj trgovanje pri ekstremnoj volatilnosti

### Long Term:
1. **Risk management**: Implementiraj max daily drawdown limit
2. **Position sizing**: Dinamički prilagodi lot size na osnovu equity
3. **Hedging optimization**: Optimizuj uslove kada hedging treba da se aktivira

## Primjer analize

Ako u CSV-u vidiš:
```
Event: CLOSE, Profit: -150, Spread: 25, MAAngle: 65, Reason: "MaxBuyProfit(50) > 50"
Event: CLOSE, Profit: -120, Spread: 18, MAAngle: 58, Reason: "MaxSellProfit(60) > 50"
```

**Zaključak**: Gubici se dešavaju pri visokom spread-u i visokom MA uglu.

**Akcija**: Dodaj filter da ne otvara pozicije ako:
- Spread > 15 points
- MAAngle > 45 degrees (ekstremni momentum)

## Dodatne opcije

Možeš dodati u kod:
```mql5
// Max drawdown protection
if (g_currentDrawdownPercent > 15.0) {
    CloseAllOrdersOfType("buy", "Max drawdown protection");
    CloseAllOrdersOfType("sell", "Max drawdown protection");
}

// Max daily loss protection
double dailyPL = AccountInfoDouble(ACCOUNT_BALANCE) - g_sessionStartBalance;
if (dailyPL < -500) {  // Max 500 loss per session
    CloseAllOrdersOfType("buy", "Max daily loss limit");
    CloseAllOrdersOfType("sell", "Max daily loss limit");
}
```

## Lokacija fajlova

CSV log fajlovi se čuvaju u:
```
MetaTrader5/MQL5/Files/Headging_v10_Log_*.csv
```

## Pitanja?

Sistem logovanja je sada kompletan i trebao bi da ti omogući:
✅ Identifikaciju problematičnih trade-ova
✅ Analizu uslova koji dovode do drawdown-a
✅ Realtime praćenje rizika
✅ Istorijsku analizu performansi

Srećno! 🎯
