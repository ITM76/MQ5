//+------------------------------------------------------------------+
//|                                                      Grid-v1.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 24.03.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

//--- Includes (only those actually used)
#include <Arrays/ArrayDouble.mqh>
#include <Trade/Trade.mqh>

input int MagicNumber = 12345;                 // Unique identifier for trades
input string Symbols = "EURUSD,GBPUSD,EURJPY"; // Comma-separated list of symbols
input int Step01 = 40;                         // Initial step in points
input int Step02 = 60;                         // Step between orders in points
input double Lot = 0.01;                       // Lot size
input int Spread = 15;                         // Permissible price deviation in points
input double CommissionPerLot = 6.5;           // Commission per lot (for profit calculation)
input double ProfitAllTarget = 1.0;            // Target profit in currency
input double ProfitPerSymbol = 0.5;            // Target profit per order in currency
input double MaxDrawdown = -10;                // Maximum drawdown per order in currency

//--- NEW: 8MA Angle Parameters
input group "=== 8MA Angle Filter ===" input bool Enable8MAAngleFilter = true; // Enable 8MA angle filter
input int MA_Period = 8;                                                       // Moving Average period
input int AngleLookback = 3;                                                   // Bars to look back for angle calculation
input double AngleThreshold = 60.0;                                            // Minimum angle in degrees for entry
input ENUM_MA_METHOD MA_Method = MODE_SMA;                                     // MA calculation method

CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
MqlTick previous_tick;
CArrayDouble priceHistory;
CArrayDouble volumeHistory;
CArrayDouble timeHistory;

string SymbolArray[5];
int ordersCount[5];
int pendingOrdersCount[5];
double profit[5];
int spreadPoints[5];
int SymbolCount = 0;

//--- NEW: 8MA variables
double ma8Buffer[];   // Buffer for 8MA values
double angleBuffer[]; // Buffer for angle values
int handleMA8;        // Handle for 8MA indicator

int OnInit()
{
   //--- Set magic number for trade object
   trade.SetExpertMagicNumber(MagicNumber);

   SymbolCount = StringSplit(Symbols, ',', SymbolArray);
   for (int i = 0; i < SymbolCount; i++)
   {
      ordersCount[i] = 0;
      profit[i] = 0.0;
      spreadPoints[i] = 0;
      pendingOrdersCount[i] = 0;
   }
   //--- NEW: Initialize 8MA indicator
   handleMA8 = iMA(_Symbol, PERIOD_CURRENT, MA_Period, 0, MA_Method, PRICE_CLOSE);
   if (handleMA8 == INVALID_HANDLE)
   {
      Print("Failed to create MA indicator!");
      return INIT_FAILED;
   }
   //--- Set buffer sizes
   ArraySetAsSeries(ma8Buffer, true);
   ArraySetAsSeries(angleBuffer, true);

   return (INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
}

void OnTick()
{
   int spreadReadyCount = 0;
   Update8MAAngle();

   for (int i = 0; i < SymbolCount; i++)
   {
      GetSpread(SymbolArray[i], i);
      if (spreadPoints[i] > Spread)
      {
         Print("Spread for ", SymbolArray[i], " is too high: ", spreadPoints[i], " points. No trades will be placed.");
         continue;
      }
      spreadReadyCount++;
   }
   if (spreadReadyCount == SymbolCount)
   {
      for (int i = 0; i < SymbolCount; i++)
      {
         CountPositionsAndProfit(SymbolArray[i], i);
         CountPendingOrders(SymbolArray[i], i);
         if (ordersCount[i] == 0 && pendingOrdersCount[i] == 0 && (angleBuffer[0] >= AngleThreshold || angleBuffer[0] <= -AngleThreshold))
         {
            PlaceInitialOrders(SymbolArray[i]);
         }
      }
   }

   double totalProfit = 0.0;
   for (int i = 0; i < SymbolCount; i++)
   {
      totalProfit += profit[i];
   }
   if (totalProfit >= ProfitAllTarget)
   {
      for (int i = 0; i < SymbolCount; i++)
      {
         CloseAllOrdersOfType("buy", SymbolArray[i]);
         CloseAllOrdersOfType("sell", SymbolArray[i]);
         CloseAllOrdersOfType("buyStop", SymbolArray[i]);
         CloseAllOrdersOfType("sellStop", SymbolArray[i]);
      }
   }
   if (totalProfit < MaxDrawdown)
   {
      for (int i = 0; i < SymbolCount; i++)
      {
         if (profit[i] >= ProfitPerSymbol)
         {
            CloseAllOrdersOfType("buy", SymbolArray[i]);
            CloseAllOrdersOfType("sell", SymbolArray[i]);
            CloseAllOrdersOfType("buyStop", SymbolArray[i]);
            CloseAllOrdersOfType("sellStop", SymbolArray[i]);
         }
      }
   }
   DisplayInfo();
}

void PlaceInitialOrders(string symbol)
{
   double priceSymbol = GetCurrentPrice(symbol);
   double pointSymbol = SymbolInfoDouble(symbol, SYMBOL_POINT);

   ExecuteTrade("buyStop", symbol, priceSymbol + Step01 * pointSymbol, Lot);
   ExecuteTrade("sellStop", symbol, priceSymbol - Step01 * pointSymbol, Lot);
   for (int i = 1; i <= 9; i++)
   {
      ExecuteTrade("buyStop", symbol, priceSymbol + Step01 * pointSymbol + i * Step02 * pointSymbol, Lot);
      ExecuteTrade("sellStop", symbol, priceSymbol - Step01 * pointSymbol - i * Step02 * pointSymbol, Lot);
   }
}

//+------------------------------------------------------------------+
//| Update 8MA and calculate angle                                   |
//+------------------------------------------------------------------+
void Update8MAAngle()
{
   if (handleMA8 == INVALID_HANDLE)
      return;

   //--- Copy MA values
   int copied = CopyBuffer(handleMA8, 0, 0, MA_Period + AngleLookback + 1, ma8Buffer);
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
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, string symbol, double price = 0.0, double lots = 0.0, double sl = 0.0, double tp = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(lots, symbol, price, sl, tp))
      {
         tradeId = trade.ResultOrder();
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(lots, symbol, price, sl, tp))
      {
         tradeId = trade.ResultOrder();
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(lots, price, symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(lots, price, symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
      }
      else
      {
         Print("Failed to execute SellStop order: ", trade.ResultRetcodeDescription());
      }
   }
   Print("ExecuteTrade: tradeType=", tradeType, ", TradeID=", tradeId, ", CurrentDrawdown=", AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE));
}

//+------------------------------------------------------------------+
//| Get the current close price                                      |
//+------------------------------------------------------------------+
double GetCurrentPrice(string symbol)
{
   return iClose(symbol, PERIOD_CURRENT, 0);
}

void CountPendingOrders(string symbol, int index)
{
   int count = 0;
   for (int i = 0; i < OrdersTotal(); i++)
   {
      ulong ticket = OrderGetTicket(i);
      if (OrderSelect(ticket))
      {
         if (OrderGetString(ORDER_SYMBOL) == symbol && OrderGetInteger(ORDER_MAGIC) == MagicNumber)
         {
            count++;
         }
      }
   }
   pendingOrdersCount[index] = count;
}

void CountPositionsAndProfit(string symbol, int index)
{
   double totalProfit = 0.0;
   int count = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (PositionSelectByTicket(ticket))
      {
         if (PositionGetString(POSITION_SYMBOL) == symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         {
            double profit = PositionGetDouble(POSITION_PROFIT) - (CommissionPerLot * Lot);
            totalProfit += profit;
            count++;
         }
      }
   }
   ordersCount[index] = count;
   profit[index] = totalProfit;
}

void GetSpread(string symbol, int index)
{
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   if (ask != 0 && bid != 0)
   {
      spreadPoints[index] = (ask - bid) / SymbolInfoDouble(symbol, SYMBOL_POINT);
   }
}

//+------------------------------------------------------------------+
//| Close all orders of specific type                               |
//+------------------------------------------------------------------+
void CloseAllOrdersOfType(string tradeType, string symbol = "")
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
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
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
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
            if (ordInfo.Symbol() == symbol &&
                (MagicNumber == 0 || ordInfo.Magic() == MagicNumber) &&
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

void DisplayInfo()
{
   string info = "Angle:\n";
   info += "Current 8MA Angle = " + DoubleToString(angleBuffer[0], 2) + " degrees\n";
   info += "------------------------------------------\n";

   info += "Current Grid Status:\n";
   double totalProfit = 0.0;
   for (int i = 0; i < SymbolCount; i++)
   {
      totalProfit += profit[i];
      info += SymbolArray[i] + ": " + IntegerToString(ordersCount[i]) + " orders, Profit = " + DoubleToString(profit[i], 2) + ", Spread = " + IntegerToString(spreadPoints[i]) + " points\n";
   }
   info += "------------------------------------------\n";
   info += "Total profit = " + DoubleToString(totalProfit, 2) + "\n";
   Comment(info);
}