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
static input double InpCommission = 6;

double tradingLots = 0;
MqlTick currentTick, previousTick;
int currentSpreadPoints = 0;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   //---
   trade.SetExpertMagicNumber(InpMagicnumber);
   //---
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   //---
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
double g_maxBuyProfit = DBL_MIN;
double g_maxSellProfit = DBL_MIN;
double g_8maAngle = 0.0;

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

      // Reset max if price is 20 points above min and min/max distance >= 60 points
      if (g_minPrice != DBL_MAX && price >= g_minPrice + 20 * point && MathAbs(g_maxPrice - g_minPrice) >= 60 * point)
      {
         g_maxPrice = price;
         g_minPrice = price;
      }
      // Reset min if price is 20 points below max and min/max distance >= 60 points
      else if (g_maxPrice != -DBL_MAX && price <= g_maxPrice - 20 * point && MathAbs(g_maxPrice - g_minPrice) >= 60 * point)
      {
         g_minPrice = price;
         g_maxPrice = price;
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
   int maPeriod = 8;
   double angle = 0.0;
   int maHandle = iMA(_Symbol, PERIOD_CURRENT, maPeriod, 0, MODE_SMA, PRICE_CLOSE);
   if (maHandle == INVALID_HANDLE)
      return 0.0;

   double maBuf[2];
   if (CopyBuffer(maHandle, 0, 0, 2, maBuf) == 2)
   {
      double delta = maBuf[0] - maBuf[1];
      angle = MathArctan(delta / _Point) * 180.0 / M_PI;
   }
   IndicatorRelease(maHandle);
   return angle;
}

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

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", tradingLots);
         LogOrderEvent("ORDER OPENED (BUY)", tradeId);
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", tradingLots);
         LogOrderEvent("ORDER OPENED (SELL)", tradeId);
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute SellStop order: ", trade.ResultRetcodeDescription());
      }
   }
   Print("ExecuteTrade: tradeType=", tradeType, ", TradeID=", tradeId, ", CurrentDrawdown=", AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE));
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

   // Track profit, commission, and order counts
   TrackProfitAndOrders();

   // Track per-order max drawdown for all open positions
   UpdateOrderDrawdowns();

   UpdateMinMaxAndDrawLines();

   //--- Calculate and show 8MA angle in comment
   g_8maAngle = CalculateMA8Angle();

   //--- Crossing logic and info
   string crossInfo = UpdateCrossingInfo();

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
   fullComment += "BuyProfit: " + DoubleToString(g_buyProfit, 2) + "\n";
   fullComment += "SellProfit: " + DoubleToString(g_sellProfit, 2) + "\n";
   fullComment += "MaxBuyProfit: " + (g_maxBuyProfit == DBL_MIN ? "0" : DoubleToString(g_maxBuyProfit, 2)) + "\n";
   fullComment += "MaxSellProfit: " + (g_maxSellProfit == DBL_MIN ? "0" : DoubleToString(g_maxSellProfit, 2)) + "\n";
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
   // Only check spread if there are no open positions (to avoid excessive log spam)
   static int lastSpreadLogged = -1;
   if (g_buyOrders == 0 && g_sellOrders == 0 && currentSpreadPoints > 10)
   {
      if (currentSpreadPoints != lastSpreadLogged)
      {
         Print("Trade: Spread too high (", currentSpreadPoints, "), no open positions. Skipping trade.");
         lastSpreadLogged = currentSpreadPoints;
      }
      return;
   }
   // Reset log throttle if spread is OK or positions are open
   if (currentSpreadPoints <= 10 || g_buyOrders > 0 || g_sellOrders > 0)
      lastSpreadLogged = -1;

   if (g_buyOrders == 0 && g_sellOrders == 0)
   {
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
   /*if (g_buyOrders > 0 && g_sellOrders == 0 && g_maxBuyProfit > 40)
   {
      Print("Closing all BUY orders as profit exceeded threshold.");
      CloseAllOrdersOfType("buy");
      g_maxBuyProfit = -DBL_MAX;
   }
   if (g_sellOrders > 0 && g_buyOrders == 0 && g_maxSellProfit > 40)
   {
      Print("Closing all SELL orders as profit exceeded threshold.");
      CloseAllOrdersOfType("sell");
      g_maxSellProfit = -DBL_MAX;
   }*/
   if (g_buyOrders > 0 && g_sellOrders == 0)
   {
      if (g_toRecover == 0 && g_buyProfit >= 20 && g_maxBuyProfit > g_buyProfit && (g_maxBuyProfit - g_buyProfit) >= 20)
      {
         CloseAllOrdersOfType("buy");
         g_maxBuyProfit = DBL_MIN;
         return;
      }
      if (g_toRecover == 0 && g_buyProfit <= -20)
      {
         ExecuteTrade("sell");
         g_maxSellProfit = DBL_MIN;
         g_toRecover -= g_buyProfit - InpCommission * 2;
         return;
      }
      if (g_toRecover != 0)
      {
         if (g_buyOrders == 1 && g_recoveryPoint < 0 && g_recoveryPoint > g_buyProfit && MathAbs(g_recoveryPoint - g_buyProfit) >= 10)
         {
            ExecuteTrade("sell");
            g_maxSellProfit = DBL_MIN;
            g_toRecover -= MathAbs(g_recoveryPoint - g_buyProfit) - InpCommission;
            return;
         }
         if (g_buyOrders == 1 && g_8maAngle > 60 && MathAbs(g_recoveryPoint - g_buyProfit) >= 15)
         {
            ExecuteTrade("sell");
            g_maxSellProfit = DBL_MIN;
            g_toRecover += MathAbs(g_recoveryPoint - g_buyProfit) - InpCommission;
            return;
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
                        if (profit > 0 && profit >= 12)
                        {
                           ulong ticket = posInfo.Ticket();
                           trade.PositionClose(ticket);
                           g_toRecover += g_recoveryPoint - g_buyOrders;
                           ;
                           /*if (g_toRecover + g_buyProfit > 50)
                           {
                              CloseAllOrdersOfType("buy");
                              CloseAllOrdersOfType("sell");
                              g_toRecover = 0;
                              break;
                              return;
                           }*/
                           ExecuteTrade("sell");
                           g_toRecover -= InpCommission;
                           g_maxSellProfit = DBL_MIN;

                           break;
                        }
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
         g_maxSellProfit = DBL_MIN;
         return;
      }
      if (g_toRecover == 0 && g_sellProfit <= -20)
      {
         ExecuteTrade("buy");
         g_maxBuyProfit = DBL_MIN;
         g_toRecover -= g_sellProfit - InpCommission * 2;
         return;
      }
      if (g_toRecover != 0)
      {
         if (g_sellOrders == 1 && g_recoveryPoint < 0 && g_recoveryPoint > g_sellProfit && MathAbs(g_recoveryPoint - g_sellProfit) >= 10)
         {
            ExecuteTrade("buy");
            g_maxBuyProfit = DBL_MIN;
            g_toRecover -= MathAbs(g_recoveryPoint - g_sellProfit) - InpCommission;
            return;
         }
         if (g_sellOrders == 1 && g_8maAngle < -60 && MathAbs(g_recoveryPoint - g_sellProfit) >= 15)
         {
            ExecuteTrade("buy");
            g_maxBuyProfit = DBL_MIN;
            g_toRecover += MathAbs(g_recoveryPoint - g_sellProfit) - InpCommission;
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
                        if (profit > 0 && profit >= 12)
                        {
                           ulong ticket = posInfo.Ticket();
                           trade.PositionClose(ticket);
                           g_toRecover += g_recoveryPoint - g_sellOrders;
                           /*if (g_toRecover + g_sellProfit > 50)
                           {
                              CloseAllOrdersOfType("buy");
                              CloseAllOrdersOfType("sell");
                              g_toRecover = 0;
                              break;
                              return;
                           }*/
                           ExecuteTrade("buy");
                           g_maxBuyProfit = DBL_MIN;
                           g_toRecover -= InpCommission;
                           break;
                        }
                     }
                  }
               }
            }
         }
      }
   }
   if (g_buyOrders > 0 && g_sellOrders > 0)
   {
      if (g_buyProfit > 20 && g_maxBuyProfit > g_buyProfit && (g_maxBuyProfit - g_buyProfit) >= 20)
      {
         ExecuteTrade("sell");
         CloseAllOrdersOfType("buy");

         g_maxBuyProfit = DBL_MIN;
         g_toRecover -= InpCommission;
         g_recoveryPoint = g_sellProfit;
         return;
      }
      if (g_sellProfit > 20 && g_maxSellProfit > g_sellProfit && (g_maxSellProfit - g_sellProfit) >= 20)
      {
         ExecuteTrade("buy");
         CloseAllOrdersOfType("sell");

         g_maxSellProfit = DBL_MIN;
         g_toRecover -=
             InpCommission;
         g_recoveryPoint = g_buyProfit;
         return;
      }
   }
}