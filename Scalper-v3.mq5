//+------------------------------------------------------------------+
//|                                                   Scalper-v3.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 16.04.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

// --- Panel settings ---
#define PANEL_NAME "SpreadPanel"
#define LBL_TITLE "LblTitle"
#define LBL_SPREAD "LblSpread"
#define LBL_BUY_H "LblBuyH"
#define LBL_BUY_V "LblBuyV"
#define LBL_SELL_H "LblSellH"
#define LBL_SELL_V "LblSellV"
#define LBL_TOTAL_H "LblTotalH"
#define LBL_TOTAL_V "LblTotalV"
#define LBL_EARN_H "LblEarnH"
#define LBL_EARN_V "LblEarnV"
#define LBL_ANGLE_H "LblAngleH"
#define LBL_ANGLE_V "LblAngleV"

input int PanelX = 30; // Panel X position
input int PanelY = 30; // Panel Y position

// Moving Average period
input int AngleLookback = 3;               // Bars to look back for angle calculation
input double AngleThreshold = 5.0;         // Minimum angle in degrees for entry
input ENUM_MA_METHOD MA_Method = MODE_SMA; // MA calculation method
//--- NEW: 8MA variables
double ma8Buffer[];   // Buffer for 8MA values
double angleBuffer[]; // Buffer for angle values
int handleMA8;        // Handle for 8MA indicator
double currentAngle = 0;

// --- MA Angle settings ---
input int MA_Period = 8;        // MA period
input double AngleBuy = 60.0;   // Angle threshold for BUY (degrees)
input double AngleSell = -60.0; // Angle threshold for SELL (degrees)
input double LotSize = 0.01;    // Trade lot size
input int MagicNumber = 202600; // Magic number
input double InpCommission = 7; // Commission per lot
input int MaxSpreadPoints = 20; // Max spread to allow trade (pts)
// --- Stop Loss / Take Profit / Trailing ---
input int SL_Points = 150;  // Stop Loss in points (0 = disabled)
input int TP_Points = 300;  // Take Profit in points (0 = disabled)
input int TrailPoints = 80; // Trailing Stop distance in points (0 = disabled)
input int TrailStep = 20;   // Trailing Stop step in points
int g_maHandle = INVALID_HANDLE;
double g_prevAngle = 0.0;
int g_logHandle = INVALID_HANDLE;
datetime g_sessionStart = 0;

// Track last open positions to detect external SL/TP closes
ulong g_lastBuyTicket = 0;
ulong g_lastSellTicket = 0;
bool g_buyActive = false;
bool g_sellActive = false;

double g_lastCrossPrice = 0.0;
datetime g_lastCrossTime = 0;
double g_prevCrossPrice = 0.0;
datetime g_prevCrossTime = 0;
// Store last processed candle time for crossing logic
datetime g_lastCandleTime = 0;

// --- Logging ---
input bool EnableLog = true;                     // Enable CSV logging
input string LogFileName = "Scalper-v3_log.csv"; // Log file name (in MQL5/Files/)

//+------------------------------------------------------------------+
//| Logging helpers                                                  |
//+------------------------------------------------------------------+
void LogInit()
{
   if (!EnableLog)
      return;

   g_sessionStart = TimeCurrent();

   MqlDateTime dt;
   TimeToStruct(g_sessionStart, dt);
   string dateStr = StringFormat("%04d%02d%02d_%02d%02d",
                                 dt.year, dt.mon, dt.day, dt.hour, dt.min);

   string fileName = "Scalper-v3_" + _Symbol + "_" + dateStr + ".csv";

   g_logHandle = FileOpen(fileName, FILE_WRITE | FILE_TXT | FILE_COMMON);

   if (g_logHandle == INVALID_HANDLE)
   {
      Print("Log file open FAILED, error: ", GetLastError());
      return;
   }

   FileWriteString(g_logHandle,
                   "Time,Symbol,Event,Direction,Price,Volume,Angle,PrevAngle,Spread,Profit,Comment\n");
   FileFlush(g_logHandle);
   Print("Log file CREATED (Common\\Files\\", fileName, ")");
}

void LogClose()
{
   if (g_logHandle != INVALID_HANDLE)
   {
      FileClose(g_logHandle);
      g_logHandle = INVALID_HANDLE;
   }
}

void LogEvent(string event, string direction, double price, double volume,
              double angle, double spread, double profit, string comment)
{
   if (!EnableLog || g_logHandle == INVALID_HANDLE)
      return;
   string line = StringFormat("%s,%s,%s,%s,%s,%.2f,%.2f,%.2f,%d,%.2f,%s\n",
                              TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
                              _Symbol, event, direction,
                              DoubleToString(price, _Digits),
                              volume, angle, g_prevAngle,
                              (int)spread, profit, comment);
   FileWriteString(g_logHandle, line);
   FileFlush(g_logHandle);
}

void LogBarState(double angle)
{
   if (!EnableLog || g_logHandle == INVALID_HANDLE)
      return;
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   string line = StringFormat("%s,%s,BAR,,%s,0,%.2f,%.2f,%d,0,\n",
                              TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
                              _Symbol,
                              DoubleToString(bid, _Digits),
                              angle, g_prevAngle, spread);
   FileWriteString(g_logHandle, line);
   FileFlush(g_logHandle);
}

//+------------------------------------------------------------------+
//| Get supported filling mode for the symbol                       |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   int filling = (int)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if ((filling & SYMBOL_FILLING_FOK) != 0)
      return ORDER_FILLING_FOK;
   if ((filling & SYMBOL_FILLING_IOC) != 0)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Calculate 8 MA angle in degrees                                  |
//+------------------------------------------------------------------+
double GetMAAngle()
{
   double maVal[3];
   if (CopyBuffer(g_maHandle, 0, 0, 3, maVal) < 3)
      return 0.0;

   double pointsPerBar = maVal[0] - maVal[1];
   double angle = MathArctan(pointsPerBar / _Point) * 180.0 / M_PI;
   return angle;
}

//+------------------------------------------------------------------+
//| Update 8MA and calculate angle                                   |
//+------------------------------------------------------------------+
void Update8MAAngle()
{
   if (g_maHandle == INVALID_HANDLE)
      return;

   //--- Copy MA values
   int copied = CopyBuffer(g_maHandle, 0, 0, MA_Period + AngleLookback + 1, ma8Buffer);
   if (copied <= AngleLookback)
      return;

   //--- Calculate angle
   double currentMA = ma8Buffer[0];
   double pastMA = ma8Buffer[AngleLookback];

   // Avoid division by zero and invalid values
   if (pastMA == 0 || MathAbs(pastMA) < 0.000001)
   {
      angleBuffer[0] = 0;
      return;
   }

   // Calculate price change percentage over the lookback period
   double priceChangePercent = ((currentMA - pastMA) / pastMA) * 100;

   // Convert to angle (simplified calculation for HFT)
   // Using arctan to get angle in degrees: angle = arctan(priceChangePercent) * (180/π)
   double angleRad = MathArctan(priceChangePercent);
   double angleDeg = angleRad * (180.0 / M_PI);

   // Store in buffer
   if (ArraySize(angleBuffer) < 1)
   {
      ArrayResize(angleBuffer, 100);
      ArraySetAsSeries(angleBuffer, true);
   }

   angleBuffer[0] = angleDeg;

   // Shift previous values
   for (int i = ArraySize(angleBuffer) - 1; i > 0; i--)
   {
      angleBuffer[i] = angleBuffer[i - 1];
   }
}

//+------------------------------------------------------------------+
//| Check if there is an open position for this symbol/magic        |
//+------------------------------------------------------------------+
bool HasOpenPosition(ENUM_POSITION_TYPE type)
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (PositionSelectByTicket(ticket))
      {
         if (PositionGetString(POSITION_SYMBOL) == _Symbol &&
             PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
             PositionGetInteger(POSITION_TYPE) == type)
            return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Open a market order                                              |
//+------------------------------------------------------------------+
void OpenOrder(ENUM_ORDER_TYPE orderType)
{
   // Spread filter
   int currentSpread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if (currentSpread > MaxSpreadPoints)
   {
      LogEvent("ORDER_BLOCKED", (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL",
               SymbolInfoDouble(_Symbol, SYMBOL_BID), 0, g_prevAngle,
               currentSpread, 0,
               StringFormat("spread=%d > max=%d", currentSpread, MaxSpreadPoints));
      return;
   }

   // Close opposite position first (netting account fix)
   if (orderType == ORDER_TYPE_BUY && HasOpenPosition(POSITION_TYPE_SELL))
      ClosePositionsByType(POSITION_TYPE_SELL);
   else if (orderType == ORDER_TYPE_SELL && HasOpenPosition(POSITION_TYPE_BUY))
      ClosePositionsByType(POSITION_TYPE_BUY);

   MqlTradeRequest req = {};
   MqlTradeResult res = {};

   req.action = TRADE_ACTION_DEAL;
   req.symbol = _Symbol;
   req.volume = LotSize;
   req.type = orderType;
   req.price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                             : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   req.deviation = 10;
   req.magic = MagicNumber;
   req.comment = "Scalper-v3 MA angle";
   req.type_filling = GetFillingMode();

   double slDist = (SL_Points > 0) ? SL_Points * _Point : 0;
   double tpDist = (TP_Points > 0) ? TP_Points * _Point : 0;
   if (orderType == ORDER_TYPE_BUY)
   {
      if (slDist > 0)
         req.sl = NormalizeDouble(req.price - slDist, _Digits);
      if (tpDist > 0)
         req.tp = NormalizeDouble(req.price + tpDist, _Digits);
   }
   else
   {
      if (slDist > 0)
         req.sl = NormalizeDouble(req.price + slDist, _Digits);
      if (tpDist > 0)
         req.tp = NormalizeDouble(req.price - tpDist, _Digits);
   }

   if (!OrderSend(req, res))
   {
      Print("OrderSend error: ", GetLastError());
      LogEvent("ORDER_FAIL", (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL",
               req.price, req.volume, g_prevAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0,
               StringFormat("err=%d SL=%.5f TP=%.5f", GetLastError(), req.sl, req.tp));
   }
   else
   {
      if (orderType == ORDER_TYPE_BUY)
      {
         g_lastBuyTicket = res.order;
         g_buyActive = true;
      }
      else
      {
         g_lastSellTicket = res.order;
         g_sellActive = true;
      }
      LogEvent("OPEN", (orderType == ORDER_TYPE_BUY) ? "BUY" : "SELL",
               res.price, req.volume, g_prevAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0,
               StringFormat("ticket=%d SL=%.5f TP=%.5f", res.order, req.sl, req.tp));
   }
}

//+------------------------------------------------------------------+
//| Trailing Stop: move SL to lock in profit                        |
//+------------------------------------------------------------------+
void ApplyTrailingStop()
{
   if (TrailPoints <= 0)
      return;

   double trail = TrailPoints * _Point;
   double step = TrailStep * _Point;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (!PositionSelectByTicket(ticket))
         continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if (PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL = PositionGetDouble(POSITION_SL);
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      double newSL = 0;
      if (posType == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         newSL = NormalizeDouble(bid - trail, _Digits);
         // Only move SL if it improves by at least one step
         if (newSL > currentSL + step || currentSL == 0)
         {
            MqlTradeRequest req = {};
            MqlTradeResult res = {};
            req.action = TRADE_ACTION_SLTP;
            req.symbol = _Symbol;
            req.position = ticket;
            req.sl = newSL;
            req.tp = PositionGetDouble(POSITION_TP);
            OrderSend(req, res);
         }
      }
      else // SELL
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         newSL = NormalizeDouble(ask + trail, _Digits);
         if (newSL < currentSL - step || currentSL == 0)
         {
            MqlTradeRequest req = {};
            MqlTradeResult res = {};
            req.action = TRADE_ACTION_SLTP;
            req.symbol = _Symbol;
            req.position = ticket;
            req.sl = newSL;
            req.tp = PositionGetDouble(POSITION_TP);
            OrderSend(req, res);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close all positions of given type for this symbol/magic         |
//+------------------------------------------------------------------+
void ClosePositionsByType(ENUM_POSITION_TYPE posType)
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (!PositionSelectByTicket(ticket))
         continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if (PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;
      if (PositionGetInteger(POSITION_TYPE) != posType)
         continue;

      MqlTradeRequest req = {};
      MqlTradeResult res = {};
      req.action = TRADE_ACTION_DEAL;
      req.symbol = _Symbol;
      req.volume = PositionGetDouble(POSITION_VOLUME);
      req.position = ticket;
      req.type = (posType == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      req.price = (posType == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                                                 : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      req.deviation = 10;
      req.magic = MagicNumber;
      req.comment = "Scalper-v3 close";
      req.type_filling = GetFillingMode();

      if (!OrderSend(req, res))
      {
         Print("ClosePosition error: ", GetLastError());
         LogEvent("CLOSE_FAIL", (posType == POSITION_TYPE_BUY) ? "BUY" : "SELL",
                  req.price, req.volume, g_prevAngle,
                  SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0,
                  StringFormat("err=%d ticket=%d", GetLastError(), (int)ticket));
      }
      else
      {
         double posProfit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if (posType == POSITION_TYPE_BUY)
            g_buyActive = false;
         else
            g_sellActive = false;
         LogEvent("CLOSE", (posType == POSITION_TYPE_BUY) ? "BUY" : "SELL",
                  res.price, req.volume, g_prevAngle,
                  SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), posProfit,
                  StringFormat("EA_CLOSE ticket=%d profit=%.2f", (int)ticket, posProfit));
      }
   }
}

//+------------------------------------------------------------------+
//| Detect SL/TP closes and log them                                |
//+------------------------------------------------------------------+
void CheckExternalCloses(double angle)
{
   // BUY position was tracked but no longer exists
   if (g_buyActive && !HasOpenPosition(POSITION_TYPE_BUY))
   {
      g_buyActive = false;
      // Find the deal in history
      double extProfit = 0;
      string closeReason = "SL_OR_TP";
      if (HistorySelectByPosition(g_lastBuyTicket))
      {
         int dTotal = HistoryDealsTotal();
         for (int d = dTotal - 1; d >= 0; d--)
         {
            ulong dticket = HistoryDealGetTicket(d);
            if ((ENUM_DEAL_ENTRY)HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
            {
               extProfit = HistoryDealGetDouble(dticket, DEAL_PROFIT) + HistoryDealGetDouble(dticket, DEAL_SWAP);
               ENUM_DEAL_REASON reason = (ENUM_DEAL_REASON)HistoryDealGetInteger(dticket, DEAL_REASON);
               if (reason == DEAL_REASON_SL)
                  closeReason = "SL_HIT";
               else if (reason == DEAL_REASON_TP)
                  closeReason = "TP_HIT";
               else
                  closeReason = "EXT_CLOSE";
               break;
            }
         }
      }
      LogEvent("CLOSE", "BUY",
               SymbolInfoDouble(_Symbol, SYMBOL_BID), LotSize, angle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), extProfit,
               StringFormat("%s ticket=%d profit=%.2f", closeReason, (int)g_lastBuyTicket, extProfit));
      // Re-enter if angle signal still active
      if (angle > AngleBuy)
         OpenOrder(ORDER_TYPE_BUY);
   }

   // SELL position was tracked but no longer exists
   if (g_sellActive && !HasOpenPosition(POSITION_TYPE_SELL))
   {
      g_sellActive = false;
      double extProfit = 0;
      string closeReason = "SL_OR_TP";
      if (HistorySelectByPosition(g_lastSellTicket))
      {
         int dTotal = HistoryDealsTotal();
         for (int d = dTotal - 1; d >= 0; d--)
         {
            ulong dticket = HistoryDealGetTicket(d);
            if ((ENUM_DEAL_ENTRY)HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
            {
               extProfit = HistoryDealGetDouble(dticket, DEAL_PROFIT) + HistoryDealGetDouble(dticket, DEAL_SWAP);
               ENUM_DEAL_REASON reason = (ENUM_DEAL_REASON)HistoryDealGetInteger(dticket, DEAL_REASON);
               if (reason == DEAL_REASON_SL)
                  closeReason = "SL_HIT";
               else if (reason == DEAL_REASON_TP)
                  closeReason = "TP_HIT";
               else
                  closeReason = "EXT_CLOSE";
               break;
            }
         }
      }
      LogEvent("CLOSE", "SELL",
               SymbolInfoDouble(_Symbol, SYMBOL_ASK), LotSize, angle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), extProfit,
               StringFormat("%s ticket=%d profit=%.2f", closeReason, (int)g_lastSellTicket, extProfit));
      // Re-enter if angle signal still active
      if (angle < AngleSell)
         OpenOrder(ORDER_TYPE_SELL);
   }
}

//+------------------------------------------------------------------+
//| Create panel objects                                             |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Helper: create one label                                        |
//+------------------------------------------------------------------+
void MakeLabel(string name, int x, int y, string text, color clr, int fontSize, string font = "Arial")
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, font);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void CreatePanel()
{
   int panelW = 200;
   int panelH = 225;
   int x = PanelX;
   int y = PanelY;

   // Background rectangle
   ObjectCreate(0, PANEL_NAME, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_XSIZE, panelW);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_YSIZE, panelH);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BGCOLOR, (color)0x1E1E1E);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BORDER_COLOR, clrGray);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BACK, false);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_SELECTABLE, false);

   // Row 1 – Spread
   MakeLabel(LBL_TITLE, x + 8, y + 8, "Spread:", clrSilver, 9);
   MakeLabel(LBL_SPREAD, x + 90, y + 8, "-- pts", clrYellow, 9, "Arial Bold");

   // Row 2 – Buy
   MakeLabel(LBL_BUY_H, x + 8, y + 43, "Buy P/L:", clrSilver, 9);
   MakeLabel(LBL_BUY_V, x + 90, y + 43, "--", clrLime, 9, "Arial Bold");

   // Row 3 – Sell
   MakeLabel(LBL_SELL_H, x + 8, y + 78, "Sell P/L:", clrSilver, 9);
   MakeLabel(LBL_SELL_V, x + 90, y + 78, "--", clrTomato, 9, "Arial Bold");

   // Row 4 – Total
   MakeLabel(LBL_TOTAL_H, x + 8, y + 113, "Total P/L:", clrSilver, 9);
   MakeLabel(LBL_TOTAL_V, x + 90, y + 113, "--", clrWhite, 9, "Arial Bold");

   // Row 5 – Zarada (realized)
   MakeLabel(LBL_EARN_H, x + 8, y + 148, "Zarada:", clrSilver, 9);
   MakeLabel(LBL_EARN_V, x + 90, y + 148, "--", clrAqua, 9, "Arial Bold");

   // Row 6 – MA Angle
   MakeLabel(LBL_ANGLE_H, x + 8, y + 183, "Angle:", clrSilver, 9);
   MakeLabel(LBL_ANGLE_V, x + 90, y + 183, "--", clrWhite, 9, "Arial Bold");
}

//+------------------------------------------------------------------+
//| Delete panel objects                                             |
//+------------------------------------------------------------------+
void DeletePanel()
{
   ObjectDelete(0, PANEL_NAME);
   ObjectDelete(0, LBL_TITLE);
   ObjectDelete(0, LBL_SPREAD);
   ObjectDelete(0, LBL_BUY_H);
   ObjectDelete(0, LBL_BUY_V);
   ObjectDelete(0, LBL_SELL_H);
   ObjectDelete(0, LBL_SELL_V);
   ObjectDelete(0, LBL_TOTAL_H);
   ObjectDelete(0, LBL_TOTAL_V);
   ObjectDelete(0, LBL_EARN_H);
   ObjectDelete(0, LBL_EARN_V);
   ObjectDelete(0, LBL_ANGLE_H);
   ObjectDelete(0, LBL_ANGLE_V);
}

//+------------------------------------------------------------------+
//| Update spread value on panel                                     |
//+------------------------------------------------------------------+
void UpdatePanel()
{
   // Spread
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   ObjectSetString(0, LBL_SPREAD, OBJPROP_TEXT, IntegerToString(spread) + " pts");

   // Gather position profits by type
   double buyProfit = 0.0;
   double sellProfit = 0.0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (!PositionSelectByTicket(ticket))
         continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if (PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;
      double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buyProfit += profit;
      else
         sellProfit += profit;
   }
   double totalProfit = buyProfit + sellProfit;

   // Update labels
   ObjectSetString(0, LBL_BUY_V, OBJPROP_TEXT, DoubleToString(buyProfit, 2));
   ObjectSetString(0, LBL_SELL_V, OBJPROP_TEXT, DoubleToString(sellProfit, 2));
   ObjectSetString(0, LBL_TOTAL_V, OBJPROP_TEXT, DoubleToString(totalProfit, 2));

   // Colour total green/red based on profit
   color totalColor = (totalProfit >= 0) ? clrLime : clrTomato;
   ObjectSetInteger(0, LBL_TOTAL_V, OBJPROP_COLOR, totalColor);

   // Realized profit from closed deals (this magic, this symbol)
   double realized = 0.0;
   datetime dayStart = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if (HistorySelect(dayStart, TimeCurrent()))
   {
      int total = HistoryDealsTotal();
      for (int i = 0; i < total; i++)
      {
         ulong dticket = HistoryDealGetTicket(i);
         if (HistoryDealGetString(dticket, DEAL_SYMBOL) != _Symbol)
            continue;
         if (HistoryDealGetInteger(dticket, DEAL_MAGIC) != MagicNumber)
            continue;
         if (HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_OUT ||
             HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_INOUT)
            realized += HistoryDealGetDouble(dticket, DEAL_PROFIT) + HistoryDealGetDouble(dticket, DEAL_SWAP) - InpCommission * HistoryDealGetDouble(dticket, DEAL_VOLUME);
      }
   }
   ObjectSetString(0, LBL_EARN_V, OBJPROP_TEXT, DoubleToString(realized, 2));
   color earnColor = (realized >= 0) ? clrAqua : clrOrange;
   ObjectSetInteger(0, LBL_EARN_V, OBJPROP_COLOR, earnColor);

   // MA Angle
   double angle = GetMAAngle();
   string angleStr = StringFormat("%.1f°", currentAngle);
   ObjectSetString(0, LBL_ANGLE_V, OBJPROP_TEXT, angleStr);
   color angleColor = (angle > AngleBuy) ? clrLime : (angle < AngleSell) ? clrTomato
                                                                         : clrYellow;
   ObjectSetInteger(0, LBL_ANGLE_V, OBJPROP_COLOR, angleColor);

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   //---
   g_maHandle = iMA(_Symbol, PERIOD_CURRENT, MA_Period, 0, MODE_EMA, PRICE_CLOSE);
   if (g_maHandle == INVALID_HANDLE)
   {
      Print("Failed to create MA indicator handle");
      return INIT_FAILED;
   }
   g_buyActive = false;
   g_sellActive = false;
   g_lastBuyTicket = 0;
   g_lastSellTicket = 0;
   CreatePanel();
   UpdatePanel();
   LogInit();
   if (EnableLog)
      LogEvent("INIT", "", SymbolInfoDouble(_Symbol, SYMBOL_BID), 0, 0,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0,
               StringFormat("MA=%d AngleBuy=%.1f AngleSell=%.1f Lot=%.2f",
                            MA_Period, AngleBuy, AngleSell, LotSize));
   //---
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   //---
   if (g_maHandle != INVALID_HANDLE)
      IndicatorRelease(g_maHandle);
   DeletePanel();
   if (EnableLog)
      LogEvent("DEINIT", "", SymbolInfoDouble(_Symbol, SYMBOL_BID), 0, g_prevAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0,
               StringFormat("reason=%d", reason));
   LogClose();
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

// Handle crossing logic and return info string for comment
string UpdateCrossingInfo()
{
   int maPeriod = 8;
   int maHandle = iMA(_Symbol, PERIOD_CURRENT, maPeriod, 0, MODE_SMA, PRICE_CLOSE);
   double maBuf[2];
   double price = 0.0;
   MqlTick tick;
   if (SymbolInfoTick(_Symbol, tick))
      price = (tick.ask + tick.bid) / 2.0;

   datetime lastCandleTime = iTime(_Symbol, PERIOD_CURRENT, 1);

   static int prevCrossDir = 0;
   bool crossingUpdated = false;
   if (g_lastCandleTime != lastCandleTime)
   {
      g_lastCandleTime = lastCandleTime;

      if (maHandle != INVALID_HANDLE && CopyBuffer(maHandle, 0, 1, 2, maBuf) == 2)
      {
         double prevOpen = iOpen(_Symbol, PERIOD_CURRENT, 1);
         double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
         double prevMA = maBuf[1];

         bool isValidCross = ((prevOpen > prevMA && prevClose < prevMA) || (prevOpen < prevMA && prevClose > prevMA));

         int crossDir = 0;
         if (prevClose > prevMA)
            crossDir = 1;
         else if (prevClose < prevMA)
            crossDir = -1;

         if (isValidCross && prevCrossDir != 0 && crossDir != prevCrossDir)
         {
            g_prevCrossPrice = g_lastCrossPrice;
            g_prevCrossTime = g_lastCrossTime;

            g_lastCrossPrice = prevClose;
            g_lastCrossTime = lastCandleTime;
            crossingUpdated = true;
         }
         prevCrossDir = crossDir;
         IndicatorRelease(maHandle);
      }
   }

   // Mark last crossing on chart
   string crossMark = "LAST_CROSS_MARK";
   long chartId = ChartID();
   if (ObjectFind(chartId, crossMark) < 0 || crossingUpdated)
   {
      ObjectDelete(chartId, crossMark);
      if (g_lastCrossPrice != 0.0 && g_lastCrossTime != 0)
      {
         ObjectCreate(chartId, crossMark, OBJ_VLINE, 0, g_lastCrossTime, g_lastCrossPrice);
         ObjectSetInteger(chartId, crossMark, OBJPROP_COLOR, clrBlue);
         ObjectSetInteger(chartId, crossMark, OBJPROP_WIDTH, 2);
         ObjectSetInteger(chartId, crossMark, OBJPROP_BACK, false);
      }
   }

   string crossInfo = "";
   if (g_lastCrossPrice != 0.0)
   {
      crossInfo = "Last cross price: " + DoubleToString(g_lastCrossPrice, _Digits) +
                  " at " + TimeToString(g_lastCrossTime, TIME_SECONDS);

      if (g_prevCrossPrice != 0.0)
      {
         double pointDist = MathAbs(g_lastCrossPrice - g_prevCrossPrice) / _Point;
         crossInfo += "\nPoint distance between last and previous cross: " + DoubleToString(pointDist, 1);
      }
   }
   return crossInfo;
}

void OnTick()
{
   //---
   UpdatePanel();
   ApplyTrailingStop();
   UpdateCrossingInfo();
   Update8MAAngle();
   currentAngle = (ArraySize(angleBuffer) > 0) ? angleBuffer[0] : 0;
   // Only trade on new bar
   /*static datetime lastBar = 0;
   datetime currentBar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if (currentBar == lastBar)
      return;
   lastBar = currentBar;*/

   double angle = GetMAAngle();
   LogBarState(angle);

   // Detect positions closed externally by SL/TP and re-enter if signal still valid
   CheckExternalCloses(currentAngle);

   // BUY: angle crossed above +60 → open; dropped below +60 → close
   if (g_prevAngle <= AngleBuy && currentAngle > AngleBuy)
   {
      LogEvent("SIGNAL_BUY", "BUY", SymbolInfoDouble(_Symbol, SYMBOL_ASK), LotSize, currentAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0, "angle crossed +60");
      if (!HasOpenPosition(POSITION_TYPE_BUY))
         OpenOrder(ORDER_TYPE_BUY);
   }
   else if (g_prevAngle > AngleBuy && currentAngle <= AngleBuy)
   {
      LogEvent("SIGNAL_CLOSE_BUY", "BUY", SymbolInfoDouble(_Symbol, SYMBOL_BID), 0, currentAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0, "angle dropped below +60");
      if (HasOpenPosition(POSITION_TYPE_BUY))
         ClosePositionsByType(POSITION_TYPE_BUY);
   }

   // SELL: angle crossed below -60 → open; rose above -60 → close
   if (g_prevAngle >= AngleSell && currentAngle < AngleSell)
   {
      LogEvent("SIGNAL_SELL", "SELL", SymbolInfoDouble(_Symbol, SYMBOL_BID), LotSize, currentAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0, "angle crossed -60");
      if (!HasOpenPosition(POSITION_TYPE_SELL))
         OpenOrder(ORDER_TYPE_SELL);
   }
   else if (g_prevAngle < AngleSell && currentAngle >= AngleSell)
   {
      LogEvent("SIGNAL_CLOSE_SELL", "SELL", SymbolInfoDouble(_Symbol, SYMBOL_ASK), 0, currentAngle,
               SymbolInfoInteger(_Symbol, SYMBOL_SPREAD), 0, "angle rose above -60");
      if (HasOpenPosition(POSITION_TYPE_SELL))
         ClosePositionsByType(POSITION_TYPE_SELL);
   }

   g_prevAngle = currentAngle;
}

//+------------------------------------------------------------------+
