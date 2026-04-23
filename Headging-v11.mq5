//+------------------------------------------------------------------+
//|                                                 Headging-v10.mq5 |
//|                                         Copyright 2025, YourName |
//|                                                 https://mql5.com |
//| 02.12.2025 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, YourName"
#property link "https://mql5.com"
#property version "1.00"

#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpLeverage = 1.0;
static input double InpCommission = 3.25;     // Commission per lot
static input double InpDayMaxValue = 30.0;    // Max daily profit to close all
static input double InpStartHeadging = -20.0; // Floating loss to trigger hedge
static input double InpMaxFloatLoss = -150.0; // Emergency close: max total floating loss
static input int InpSL_Points = 200;          // Hard SL per position in points (0=disabled)
static input int InpMaxPositions = 6;         // Max total open positions (buy+sell)

double tradingLots = 0;
MqlTick currentTick, previousTick;
int currentSpreadPoints = 0;
datetime lastKnownDay = 0;
double dayValue = 0.0;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);

   g_maHandle = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   if (g_maHandle == INVALID_HANDLE)
   {
      Print("Failed to create MA handle");
      return INIT_FAILED;
   }

   // Reset state
   g_maxBuyProfit = -DBL_MAX;
   g_maxSellProfit = -DBL_MAX;
   g_toRecover = 0.0;
   g_recoveryPoint = 0.0;
   g_maxPrice = -DBL_MAX;
   g_minPrice = DBL_MAX;

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   if (g_maHandle != INVALID_HANDLE)
      IndicatorRelease(g_maHandle);
   ObjectDelete(ChartID(), "MAX_LINE");
   ObjectDelete(ChartID(), "MIN_LINE");
   ObjectDelete(ChartID(), "LAST_CROSS_MARK");
   Comment("");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

double g_maxPrice = -DBL_MAX;
double g_minPrice = DBL_MAX;
double g_lastCrossPrice = 0.0;
datetime g_lastCrossTime = 0;
double g_prevCrossPrice = 0.0;
datetime g_prevCrossTime = 0;

// Store last processed candle time for crossing logic
datetime g_lastCandleTime = 0;

// Add tracking variables
double g_buyProfit = 0.0;
double g_sellProfit = 0.0;
double g_toRecover = 0.0;
double g_recoveryPoint = 0.0;
int g_buyOrders = 0;
int g_sellOrders = 0;
double g_maxBuyProfit = -DBL_MAX;
double g_maxSellProfit = -DBL_MAX;
double g_8maAngle = 0.0;

int g_maHandle = INVALID_HANDLE; // Global MA handle — created once in OnInit

struct OrderDrawdownInfo
{
   ulong ticket;
   double maxDrawdown;
   double openEquity;
   bool active;
};
OrderDrawdownInfo g_orderDrawdowns[100];
int g_orderDrawdownsCount = 0;

// Helper to update drawdown info for open orders
void UpdateOrderDrawdowns()
{
   // Update or add drawdown info for all open positions
   for (int i = 0; i < PositionsTotal(); i++)
   {
      if (posInfo.SelectByIndex(i))
      {
         ulong ticket = posInfo.Ticket();
         double equity = AccountInfoDouble(ACCOUNT_EQUITY);
         double drawdown = equity - AccountInfoDouble(ACCOUNT_BALANCE);

         // Find or add entry
         bool found = false;
         for (int j = 0; j < g_orderDrawdownsCount; j++)
         {
            if (g_orderDrawdowns[j].ticket == ticket)
            {
               found = true;
               if (drawdown < g_orderDrawdowns[j].maxDrawdown)
                  g_orderDrawdowns[j].maxDrawdown = drawdown;
               break;
            }
         }
         if (!found && g_orderDrawdownsCount < 100)
         {
            g_orderDrawdowns[g_orderDrawdownsCount].ticket = ticket;
            g_orderDrawdowns[g_orderDrawdownsCount].maxDrawdown = drawdown;
            g_orderDrawdowns[g_orderDrawdownsCount].openEquity = equity;
            g_orderDrawdowns[g_orderDrawdownsCount].active = true;
            g_orderDrawdownsCount++;
         }
      }
   }
}

bool IsNewDay()
{
   datetime currentTime = TimeCurrent();              // Get the current server time
   datetime currentDay = currentTime / 86400 * 86400; // Normalize to the start of the day (00:00)

   if (lastKnownDay != currentDay)
   {
      lastKnownDay = currentDay;
      return true;
   }
   return false;
}

// Helper to log order open/close with drawdown info
void LogOrderEvent(const string &event, ulong ticket)
{
   double maxDD = 0;
   for (int i = 0; i < g_orderDrawdownsCount; i++)
   {
      if (g_orderDrawdowns[i].ticket == ticket)
      {
         maxDD = g_orderDrawdowns[i].maxDrawdown;
         break;
      }
   }
   Print(event, " | Ticket: ", ticket, " | MaxDrawdown: ", DoubleToString(maxDD, 2));
}

// Remove closed orders from drawdown tracking
void RemoveClosedOrderDrawdown(ulong ticket)
{
   for (int i = 0; i < g_orderDrawdownsCount; i++)
   {
      if (g_orderDrawdowns[i].ticket == ticket)
      {
         // Shift left
         for (int j = i; j < g_orderDrawdownsCount - 1; j++)
            g_orderDrawdowns[j] = g_orderDrawdowns[j + 1];
         g_orderDrawdownsCount--;
         break;
      }
   }
}

void UpdateMinMaxAndDrawLines()
{
   MqlTick tick;
   if (SymbolInfoTick(_Symbol, tick))
   {
      double price = (tick.ask + tick.bid) / 2.0;
      double point = _Point;

      // Price moved up past min+20pts AND range was >= 60pts: reset only min (new uptrend floor)
      if (g_minPrice != DBL_MAX && price >= g_minPrice + 20 * point && MathAbs(g_maxPrice - g_minPrice) >= 60 * point)
      {
         g_minPrice = price; // reset only min — max keeps its level
      }
      // Price moved down past max-20pts AND range was >= 60pts: reset only max (new downtrend ceiling)
      else if (g_maxPrice != -DBL_MAX && price <= g_maxPrice - 20 * point && MathAbs(g_maxPrice - g_minPrice) >= 60 * point)
      {
         g_maxPrice = price; // reset only max — min keeps its level
      }
      else
      {
         if (price > g_maxPrice)
            g_maxPrice = price;
         if (price < g_minPrice)
            g_minPrice = price;
      }
   }

   //--- Draw/update lines for max and min
   string maxLine = "MAX_LINE";
   string minLine = "MIN_LINE";
   long chartId = ChartID();

   // Max line
   if (ObjectFind(chartId, maxLine) < 0)
      ObjectCreate(chartId, maxLine, OBJ_HLINE, 0, 0, g_maxPrice);
   ObjectSetDouble(chartId, maxLine, OBJPROP_PRICE, g_maxPrice);
   ObjectSetInteger(chartId, maxLine, OBJPROP_COLOR, clrRed);

   // Min line
   if (ObjectFind(chartId, minLine) < 0)
      ObjectCreate(chartId, minLine, OBJ_HLINE, 0, 0, g_minPrice);
   ObjectSetDouble(chartId, minLine, OBJPROP_PRICE, g_minPrice);
   ObjectSetInteger(chartId, minLine, OBJPROP_COLOR, clrGreen);
}

// Calculate the angle of the 8-period MA
double CalculateMA8Angle()
{
   if (g_maHandle == INVALID_HANDLE)
      return 0.0;

   double maBuf[2];
   if (CopyBuffer(g_maHandle, 0, 0, 2, maBuf) < 2)
      return 0.0;

   double delta = maBuf[0] - maBuf[1];
   return -(MathArctan(delta / _Point) * 180.0 / M_PI);
}

// Handle crossing logic and return info string for comment
string UpdateCrossingInfo()
{
   double maBuf[2];

   datetime lastCandleTime = iTime(_Symbol, PERIOD_CURRENT, 1);

   static int prevCrossDir = 0;
   bool crossingUpdated = false;
   if (g_lastCandleTime != lastCandleTime)
   {
      g_lastCandleTime = lastCandleTime;

      if (g_maHandle != INVALID_HANDLE && CopyBuffer(g_maHandle, 0, 1, 2, maBuf) == 2)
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
      } // end if g_maHandle
   } // end if new candle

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

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0)
{
   ulong tradeId = 0;

   double sl = 0.0;
   if (InpSL_Points > 0)
   {
      if (tradeType == "buy")
         sl = NormalizeDouble(currentTick.ask - InpSL_Points * _Point, _Digits);
      else if (tradeType == "sell")
         sl = NormalizeDouble(currentTick.bid + InpSL_Points * _Point, _Digits);
   }

   if (tradeType == "buy")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, sl, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Buy opened. Ticket=", tradeId, " Ask=", currentTick.ask, " SL=", sl);
         LogOrderEvent("ORDER OPENED (BUY)", tradeId);
      }
      else
         Print("Buy FAILED: ", trade.ResultRetcodeDescription());
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, sl, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Sell opened. Ticket=", tradeId, " Bid=", currentTick.bid, " SL=", sl);
         LogOrderEvent("ORDER OPENED (SELL)", tradeId);
      }
      else
         Print("Sell FAILED: ", trade.ResultRetcodeDescription());
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop opened. Ticket=", tradeId, " Price=", price);
      }
      else
         Print("BuyStop FAILED: ", trade.ResultRetcodeDescription());
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop opened. Ticket=", tradeId, " Price=", price);
      }
      else
         Print("SellStop FAILED: ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| Calculate pips between two prices                                |
//+------------------------------------------------------------------+
double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return MathAbs(pipsDifference);
}

//+------------------------------------------------------------------+
//| Close all orders of specific type                               |
//+------------------------------------------------------------------+
void CloseAllOrdersOfType(string tradeType)
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                     LogOrderEvent("ORDER CLOSED (BUY)", ticket);
                     RemoveClosedOrderDrawdown(ticket);
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                     LogOrderEvent("ORDER CLOSED (SELL)", ticket);
                     RemoveClosedOrderDrawdown(ticket);
                  }
                  else
                     Print("Failed to close SELL position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
   else if (tradeType == "buyStop" || tradeType == "sellStop")
   {
      int orderType = (tradeType == "buyStop") ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
      for (int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if (ordInfo.SelectByIndex(i))
         {
            ENUM_ORDER_TYPE currentOrderType = ordInfo.OrderType();
            if (ordInfo.Symbol() == _Symbol &&
                (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber) &&
                currentOrderType == orderType)
            {
               ulong ticket = ordInfo.Ticket();
               double volume = ordInfo.VolumeCurrent();
               if (trade.OrderDelete(ticket))
                  Print("Deleted ", tradeType, " order: ", ticket);
               else
                  Print("Failed to delete ", tradeType, " order: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close specific number of orders by type                         |
//+------------------------------------------------------------------+
void CloseOrdersOfTypeByNumber(string tradeType, int numberToClose)
{
   int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   int closedCount = 0;
   for (int i = PositionsTotal() - 1; i >= 0 && closedCount < numberToClose; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         int positionType = (int)PositionGetInteger(POSITION_TYPE);
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
         {
            ulong ticket = posInfo.Ticket();
            if (orderType == POSITION_TYPE_BUY)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed BUY position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close BUY position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
            else if (orderType == POSITION_TYPE_SELL)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed SELL position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close SELL position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

void TrackProfitAndOrders()
{
   g_buyProfit = 0.0;
   g_sellProfit = 0.0;
   g_buyOrders = 0;
   g_sellOrders = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
         {
            int type = (int)PositionGetInteger(POSITION_TYPE);
            double profit = PositionGetDouble(POSITION_PROFIT);

            if (type == POSITION_TYPE_BUY)
            {
               g_buyProfit += profit;
               g_buyOrders++;
               if (g_buyProfit > g_maxBuyProfit)
                  g_maxBuyProfit = g_buyProfit;
            }
            else if (type == POSITION_TYPE_SELL)
            {
               g_sellProfit += profit;
               g_sellOrders++;
               if (g_sellProfit > g_maxSellProfit)
                  g_maxSellProfit = g_sellProfit;
            }
         }
      }
   }
}

// Helper to show stats in a green panel

//+------------------------------------------------------------------+
//| Get today's closed trade profit for current symbol/magic         |
//+------------------------------------------------------------------+
double GetTodayProfit()
{
   double todayProfit = 0.0;
   datetime dayStart = TimeCurrent() / 86400 * 86400; // 00:00 server time

   // Select history for today
   HistorySelect(dayStart, TimeCurrent());

   int total = HistoryDealsTotal();
   for (int i = 0; i < total; i++)
   {
      ulong dealTicket = HistoryDealGetTicket(i);
      if (dealTicket == 0)
         continue;
      if (!HistoryDealSelect(dealTicket))
         continue;
      string symbol = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
      long magic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
      datetime closeTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);
      int entryType = (int)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
      double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
      double commission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
      // Only count closed deals for this symbol, magic, and today
      if (symbol == _Symbol && magic == InpMagicnumber && closeTime >= dayStart && entryType == DEAL_ENTRY_OUT)
         todayProfit += profit + commission; // commission is already negative (includes both legs via DEAL_ENTRY_IN too)
   }
   return todayProfit;
}

void UpdateDayValue()
{
   // GetTodayProfit already includes closed deal commission.
   // For open positions subtract estimated commission (open leg not yet in history).
   dayValue = GetTodayProfit();
   dayValue += (g_buyProfit + g_sellProfit) - (g_buyOrders + g_sellOrders) * InpCommission * InpLots;
}

void OnTick()
{
   tradingLots = InpLots;

   //--- Get current tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   currentSpreadPoints = (int)PipsBetween(currentTick.ask, currentTick.bid);

   // Reset daily tracking variables on new day
   if (IsNewDay())
   {
      g_toRecover = 0.0;
      g_recoveryPoint = 0.0;
      g_maxBuyProfit = -DBL_MAX;
      g_maxSellProfit = -DBL_MAX;
      g_maxPrice = -DBL_MAX;
      g_minPrice = DBL_MAX;
      Print("New day started — daily stats reset.");
   }

   // Track profit, commission, and order counts
   TrackProfitAndOrders();

   // Track per-order max drawdown for all open positions
   UpdateOrderDrawdowns();

   UpdateMinMaxAndDrawLines();

   //--- Calculate and show 8MA angle in comment
   g_8maAngle = CalculateMA8Angle();

   //--- Crossing logic and info
   string crossInfo = UpdateCrossingInfo();
   UpdateDayValue();
   Trade();

   string statsInfo = "BuyProfit: " + DoubleToString(g_buyProfit, 2) +
                      " | SellProfit: " + DoubleToString(g_sellProfit, 2) +
                      " | MaxBuyProfit: " + DoubleToString(g_maxBuyProfit, 2) +
                      " | MaxSellProfit: " + DoubleToString(g_maxSellProfit, 2) +
                      " | To recover: " + DoubleToString(g_toRecover, 2) +
                      " | BuyOrders: " + IntegerToString(g_buyOrders) +
                      " | SellOrders: " + IntegerToString(g_sellOrders);

   string fullComment = "";
   fullComment += "8MA Angle: " + DoubleToString(g_8maAngle, 2) + "°\n";
   fullComment += crossInfo + "\n";
   fullComment += "==== PROFIT & RECOVERY ====\n";
   fullComment += "DayValue: " + DoubleToString(dayValue, 2) + "\n";
   fullComment += "BuyProfit: " + DoubleToString(g_buyProfit, 2) + "\n";
   fullComment += "SellProfit: " + DoubleToString(g_sellProfit, 2) + "\n";
   fullComment += "MaxBuyProfit: " + (g_maxBuyProfit <= -DBL_MAX / 2 ? "0" : DoubleToString(g_maxBuyProfit, 2)) + "\n";
   fullComment += "MaxSellProfit: " + (g_maxSellProfit <= -DBL_MAX / 2 ? "0" : DoubleToString(g_maxSellProfit, 2)) + "\n";
   fullComment += "To recover: " + DoubleToString(g_toRecover, 2) + "\n";
   fullComment += "BuyOrders: " + IntegerToString(g_buyOrders) + "\n";
   fullComment += "SellOrders: " + IntegerToString(g_sellOrders) + "\n";
   fullComment += "Spread: " + IntegerToString(currentSpreadPoints) + " points\n";
   fullComment += "==========================";
   Comment(fullComment);

   //--- Expert trading logic here
}

void Trade()
{
   // Only block NEW entries outside trading hours; existing position management always runs
   bool canOpenNew = IsTradingTime();

   double totalFloat = g_buyProfit + g_sellProfit;
   int totalPositions = g_buyOrders + g_sellOrders;

   // === EMERGENCY CLOSE: total floating loss too large ===
   if (totalFloat <= InpMaxFloatLoss && totalPositions > 0)
   {
      Print("EMERGENCY CLOSE: total float=", totalFloat, " <= limit=", InpMaxFloatLoss);
      CloseAllOrdersOfType("buy");
      CloseAllOrdersOfType("sell");
      g_toRecover = 0.0;
      g_recoveryPoint = 0.0;
      return;
   }

   if (dayValue >= InpDayMaxValue * InpLots)
   {
      if (g_buyOrders > 0 || g_sellOrders > 0)
      {
         g_toRecover = 0.0;
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         return;
      }
      if (g_buyOrders == 0 && g_sellOrders == 0)
      {
         return;
      }
   }
   if (g_buyOrders == 0 && g_sellOrders == 0 && currentSpreadPoints > 10)
      return;

   if (g_buyOrders == 0 && g_sellOrders == 0)
   {
      if (!canOpenNew)
         return;

      // Max positions guard (should always be 0 here, but safety check)
      if (g_buyOrders + g_sellOrders >= InpMaxPositions)
         return;

      if (iClose(_Symbol, PERIOD_CURRENT, 1) < g_maxPrice - 30 * _Point)
      {
         Print("Trade Decision: Execute SELL. Reason: iClose < MaxPrice - 30 points");
         ExecuteTrade("sell");
         return;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > g_minPrice + 30 * _Point)
      {
         Print("Trade Decision: Execute BUY. Reason: iClose > MinPrice + 30 points");
         ExecuteTrade("buy");
         return;
      }
   }
   if (g_buyOrders > 0 && g_sellOrders == 0)
   {
      if (g_toRecover == 0 && g_buyProfit >= 20 && g_maxBuyProfit > g_buyProfit && (g_maxBuyProfit - g_buyProfit) >= 20)
      {
         CloseAllOrdersOfType("buy");
         g_maxBuyProfit = -DBL_MAX;
         g_toRecover = 0;
         return;
      }
      if (g_toRecover == 0 && g_buyProfit <= -20)
      {
         // Only hedge if under max positions limit
         if (g_buyOrders + g_sellOrders + 2 <= InpMaxPositions)
         {
            ExecuteTrade("sell");
            ExecuteTrade("sell");
            g_toRecover = g_buyProfit - InpCommission * 2;
            g_recoveryPoint = g_buyProfit;
            g_maxSellProfit = -DBL_MAX;
         }
         return;
      }
      if (g_toRecover != 0)
      {
         /*if (g_buyOrders == 1 && g_recoveryPoint < 0 && g_recoveryPoint > g_buyProfit && MathAbs(g_recoveryPoint - g_buyProfit) >= 10)
         {
            ExecuteTrade("sell");
            g_toRecover -= MathAbs(g_recoveryPoint - g_buyProfit) - InpCommission;
            g_maxSellProfit = -DBL_MAX;
            return;
         }
         if (g_buyOrders == 1 && g_8maAngle > 60 && MathAbs(g_recoveryPoint - g_buyProfit) >= 15)
         {
            ExecuteTrade("sell");
            g_toRecover += MathAbs(g_recoveryPoint - g_buyProfit) - InpCommission;
            g_maxSellProfit = -DBL_MAX;
            return;
         }*/
         if (g_buyOrders > 1)
         {
            ulong ticket1 = 0;
            double profit1 = 0.0;
            for (int i = PositionsTotal() - 1; i >= 0; i--)
            {
               if (posInfo.SelectByIndex(i))
               {
                  if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
                  {
                     int type = (int)PositionGetInteger(POSITION_TYPE);
                     double profit = PositionGetDouble(POSITION_PROFIT);

                     if (type == POSITION_TYPE_BUY)
                     {
                        if (profit1 != 0 && g_buyProfit > 0 && g_buyProfit >= 12)
                        {
                           ulong ticket = posInfo.Ticket();
                           if (profit1 > profit)
                           {
                              trade.PositionClose(ticket1);
                           }
                           else
                           {
                              trade.PositionClose(ticket);
                           }
                           g_toRecover += MathAbs(g_recoveryPoint - (g_buyProfit + profit)) - InpCommission;
                           g_toRecover -= InpCommission;
                           g_maxSellProfit = -DBL_MAX;
                           break;
                        }
                        if (profit1 != 0 && profit < 0)
                        {
                           ulong ticket = posInfo.Ticket();
                           if (profit1 < profit)
                           {
                              if (profit <= -10)
                              {
                                 trade.PositionClose(ticket1);
                                 ExecuteTrade("sell");
                              }
                           }
                           else
                           {
                              if (profit1 <= -10)
                              {
                                 trade.PositionClose(ticket);
                                 ExecuteTrade("sell");
                              }
                           }
                           g_toRecover += MathAbs(g_recoveryPoint - (g_buyProfit + profit)) - InpCommission;
                           g_toRecover -= InpCommission;
                           g_maxSellProfit = -DBL_MAX;
                           break;
                        }
                        ticket1 = posInfo.Ticket();
                        profit1 = profit;
                     }
                  }
               }
            }
         }
      }
   }

   if (g_sellOrders > 0 && g_buyOrders == 0)
   {
      if (g_toRecover == 0 && g_sellProfit >= 20 && g_maxSellProfit > g_sellProfit && (g_maxSellProfit - g_sellProfit) >= 20)
      {
         CloseAllOrdersOfType("sell");
         g_toRecover = 0;
         g_maxSellProfit = -DBL_MAX;
         return;
      }
      if (g_toRecover == 0 && g_sellProfit <= -20)
      {
         // Only hedge if under max positions limit
         if (g_buyOrders + g_sellOrders + 2 <= InpMaxPositions)
         {
            ExecuteTrade("buy");
            ExecuteTrade("buy");
            g_toRecover = g_sellProfit - InpCommission * 2;
            g_recoveryPoint = g_sellProfit;
            g_maxBuyProfit = -DBL_MAX;
         }
         return;
      }
      if (g_toRecover != 0)
      {
         /*if (g_sellOrders == 1 && g_recoveryPoint < 0 && g_recoveryPoint > g_sellProfit && MathAbs(g_recoveryPoint - g_sellProfit) >= 10)
         {
            ExecuteTrade("buy");
            g_toRecover -= MathAbs(g_recoveryPoint - g_sellProfit) - InpCommission;
            g_maxBuyProfit = -DBL_MAX;
            return;
         }
         if (g_sellOrders == 1 && g_8maAngle < -60 && MathAbs(g_recoveryPoint - g_sellProfit) >= 15)
         {
            ExecuteTrade("buy");
            g_toRecover += MathAbs(g_recoveryPoint - g_sellProfit) - InpCommission;
            g_maxBuyProfit = -DBL_MAX;
            return;
         }*/
         if (g_sellOrders > 1)
         {
            ulong ticket1 = 0;
            double profit1 = 0.0;
            for (int i = PositionsTotal() - 1; i >= 0; i--)
            {
               if (posInfo.SelectByIndex(i))
               {
                  if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
                  {
                     int type = (int)PositionGetInteger(POSITION_TYPE);
                     double profit = PositionGetDouble(POSITION_PROFIT);

                     if (type == POSITION_TYPE_SELL)
                     {
                        if (profit1 != 0 && g_sellProfit > 0 && g_sellProfit >= 12)
                        {
                           ulong ticket = posInfo.Ticket();
                           if (profit1 > profit)
                           {
                              trade.PositionClose(ticket1);
                           }
                           else
                           {
                              trade.PositionClose(ticket);
                           }
                           g_toRecover += MathAbs(g_recoveryPoint - (g_sellProfit + profit)) - InpCommission;
                           g_toRecover -= InpCommission;
                           g_maxBuyProfit = -DBL_MAX;
                           break;
                        }
                        if (profit1 != 0 && profit < 0)
                        {
                           ulong ticket = posInfo.Ticket();
                           if (profit1 < profit)
                           {
                              if (profit <= -10)
                              {
                                 trade.PositionClose(ticket1);
                                 ExecuteTrade("buy");
                              }
                           }
                           else
                           {
                              if (profit1 <= -10)
                              {
                                 trade.PositionClose(ticket);
                                 ExecuteTrade("buy");
                              }
                           }
                           g_toRecover += MathAbs(g_recoveryPoint - (g_sellProfit + profit)) - InpCommission;
                           g_toRecover -= InpCommission;
                           g_maxBuyProfit = -DBL_MAX;
                           break;
                        }
                        ticket1 = posInfo.Ticket();
                        profit1 = profit;
                     }
                  }
               }
            }
         }
      }
   }
   if (g_buyOrders > 0 && g_sellOrders > 0)
   {
      if (g_buyOrders == 1 && g_buyProfit > 20 && g_maxBuyProfit > g_buyProfit && (g_maxBuyProfit - g_buyProfit) >= 20)
      {
         ExecuteTrade("sell");
         ExecuteTrade("sell");
         CloseAllOrdersOfType("buy");
         g_maxBuyProfit = -DBL_MAX;
         g_toRecover -= InpCommission * 2;
         g_recoveryPoint = g_sellProfit; // snapshot sell profit at hedge entry
         return;
      }
      if (g_sellOrders == 1 && g_sellProfit > 20 && g_maxSellProfit > g_sellProfit && (g_maxSellProfit - g_sellProfit) >= 20)
      {
         ExecuteTrade("buy");
         ExecuteTrade("buy");
         CloseAllOrdersOfType("sell");
         g_maxSellProfit = -DBL_MAX;
         g_toRecover -= InpCommission * 2;
         g_recoveryPoint = g_buyProfit; // snapshot buy profit at hedge entry
         return;
      }
      if (g_sellOrders > 1)
      {
         for (int i = PositionsTotal() - 1; i >= 0; i--)
         {
            if (posInfo.SelectByIndex(i))
            {
               if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
               {
                  int type = (int)PositionGetInteger(POSITION_TYPE);
                  double profit = PositionGetDouble(POSITION_PROFIT);

                  if (type == POSITION_TYPE_SELL)
                  {
                     if (g_sellProfit > 0 && g_sellProfit >= 15)
                     {
                        ulong ticket = posInfo.Ticket();
                        trade.PositionClose(ticket);
                        g_toRecover += MathAbs(g_recoveryPoint - (g_sellProfit + profit)) - InpCommission;
                        g_toRecover -= InpCommission;
                        g_maxBuyProfit = -DBL_MAX;
                        break;
                     }
                  }
               }
            }
         }
         if (g_buyOrders > 1)
         {
            for (int i = PositionsTotal() - 1; i >= 0; i--)
            {
               if (posInfo.SelectByIndex(i))
               {
                  if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
                  {
                     int type = (int)PositionGetInteger(POSITION_TYPE);
                     double profit = PositionGetDouble(POSITION_PROFIT);

                     if (type == POSITION_TYPE_BUY)
                     {
                        if (g_buyProfit > 0 && g_buyProfit >= 15)
                        {
                           ulong ticket = posInfo.Ticket();
                           trade.PositionClose(ticket);
                           g_toRecover += MathAbs(g_recoveryPoint - (g_buyProfit + profit)) - InpCommission;
                           g_toRecover -= InpCommission;
                           g_maxSellProfit = -DBL_MAX;
                           break;
                        }
                     }
                  }
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Check if current time is between 2:00 and 23:00                  |
//+------------------------------------------------------------------+
bool IsTradingTime()
{
   datetime now = TimeCurrent();
   MqlDateTime dt;
   TimeToStruct(now, dt);
   int hour = (int)dt.hour;
   return (hour >= 2 && hour < 23);
}