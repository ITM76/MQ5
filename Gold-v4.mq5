//+------------------------------------------------------------------+
//|                                                      Gold-v4.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 18.03.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

//--- Includes (only those actually used)
#include <Arrays/ArrayDouble.mqh>
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
static input long MagicNumber = 123456;
static input double InpLots = 1;
input double InpCommition = 3.25;
input int InpMaxSpreadPoints = 30;
input int InpPointsFromSMA = 0;
input double InpTakeProfit = 20;
input double InpStartGrid = 50;

CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
MqlTick previous_tick;
CArrayDouble priceHistory;
CArrayDouble volumeHistory;
CArrayDouble timeHistory;

//--- Global handles for the two SMAs
int sma8Handle;
int sma20Handle;

//--- Global variables for SMA values (optional)
double sma8[];
double sma20[];
long spread = 0;

MqlTick currentTick, previousTick;

double dayValue = 0.0;
double dayValuePrev = -99999;
double buyProfit = 0.0;
double sellProfit = 0.0;
int pendingBuyOrders = 0;
int pendingSellOrders = 0;
int buyOrders = 0;
int sellOrders = 0;
double currentBuyProfitMax = -99999;
double currentSellProfitMax = -99999;
double currentBuyProfitMin = 99999;
double currentSellProfitMin = 99999;

double buyProfitLast = 0.0;
double sellProfitLast = 0.0;
double currentBuyProfitLastMax = -99999;
double currentSellProfitLastMax = -99999;
double currentBuyProfitLastMin = 99999;
double currentSellProfitLastMin = 99999;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // set magic number
   trade.SetExpertMagicNumber(MagicNumber);

   ChartSetInteger(0, CHART_SHOW_GRID, false);

   //--- Create SMA handles
   sma8Handle = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   sma20Handle = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);

   if (sma8Handle == INVALID_HANDLE || sma20Handle == INVALID_HANDLE)
   {
      Print("Failed to create SMA handles");
      return INIT_FAILED;
   }

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   spread = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   CopyBuffer(sma8Handle, MAIN_LINE, 1, 5, sma8);
   CopyBuffer(sma20Handle, MAIN_LINE, 1, 5, sma20);

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   GetStatistics();
   Trade1();
   DrawAnalytics();
}

void Trade1()
{
   if (buyOrders == 0 && sellOrders == 0 && spread > InpMaxSpreadPoints)
   {
      return;
   }
   if (buyOrders == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > sma8[1] && PipsBetween(sma8[1], currentTick.bid) > InpPointsFromSMA)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
      }
   }
   if (sellOrders == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < sma8[1] && PipsBetween(sma8[1], currentTick.ask) > InpPointsFromSMA)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
      }
   }
   if (buyOrders > 0)
   {
      if (buyOrders == 1)
      {
         if (buyProfitLast >= InpTakeProfit * InpLots)
         {
            CloseAllOrdersOfType("buy");
            return;
         }
         if (buyProfitLast <= -InpStartGrid * InpLots)
         {
            ExecuteTrade("buy", currentTick.ask, InpLots);
            return;
         }
      }
      if (buyOrders > 1)
      {
         if (buyProfitLast <= -InpStartGrid * InpLots)
         {
            ExecuteTrade("buy", currentTick.ask, InpLots);
            return;
         }
         /*if (buyProfitLast > 100 * InpLots)
         {
            CloseAllPositiveOrdersOfType("buy");
            return;
         }*/
         if (buyProfit - (buyOrders * InpCommition * 2 * InpLots) >= 0)
         {
            CloseAllOrdersOfType("buy");
            return;
         }
      }
   }
   if (sellOrders > 0)
   {
      if (sellOrders == 1)
      {
         if (sellProfitLast >= InpTakeProfit * InpLots)
         {
            CloseAllOrdersOfType("sell");
            return;
         }

         if (sellProfitLast <= -InpStartGrid * InpLots)
         {
            ExecuteTrade("sell", currentTick.bid, InpLots);
            return;
         }
      }
      if (sellOrders > 1)
      {
         if (sellProfitLast <= -InpStartGrid * InpLots)
         {
            ExecuteTrade("sell", currentTick.bid, InpLots);
            return;
         }
         /*if (sellProfitLast > 100 * InpLots)
         {
            CloseAllPositiveOrdersOfType("sell");
            return;
         }*/
         if (sellProfit - (sellOrders * InpCommition * 2 * InpLots) >= 0)
         {
            CloseAllOrdersOfType("sell");
            return;
         }
      }
   }
}

void GetStatistics()
{

   buyProfit = 0;
   sellProfit = 0;
   buyOrders = 0;
   sellOrders = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;
   buyProfitLast = -99999;
   sellProfitLast = -99999;

   int numPositions = PositionsTotal();
   for (int i = numPositions - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         string symbol = posInfo.Symbol();
         if (symbol == _Symbol && posInfo.Magic() == MagicNumber)
         {
            // Calculate total profit for the current symbol and magic number
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (positionType == POSITION_TYPE_BUY)
            {
               if (buyProfitLast < PositionGetDouble(POSITION_PROFIT))
               {
                  buyProfitLast = PositionGetDouble(POSITION_PROFIT);
               }
               buyProfit += PositionGetDouble(POSITION_PROFIT);
               buyOrders++;
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               if (sellProfitLast < PositionGetDouble(POSITION_PROFIT))
               {
                  sellProfitLast = PositionGetDouble(POSITION_PROFIT);
               }
               sellProfit += PositionGetDouble(POSITION_PROFIT);
               sellOrders++;
            }
         }
      }
   }
   currentBuyProfitMax = MathMax(currentBuyProfitMax, buyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, sellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, buyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, sellProfit);
   currentBuyProfitLastMax = MathMax(currentBuyProfitLastMax, buyProfitLast);
   currentSellProfitLastMax = MathMax(currentSellProfitLastMax, sellProfitLast);
   currentBuyProfitLastMin = MathMin(currentBuyProfitLastMin, buyProfitLast);
   currentSellProfitLastMin = MathMin(currentSellProfitLastMin, sellProfitLast);

   if (buyOrders == 0)
   {
      currentBuyProfitMin = 99999;
      currentBuyProfitMax = -99999;
      currentBuyProfitLastMin = 99999;
      currentBuyProfitLastMax = -99999;
   }
   if (sellOrders == 0)
   {
      currentSellProfitMin = 99999;
      currentSellProfitMax = -99999;
      currentSellProfitLastMin = 99999;
      currentSellProfitLastMax = -99999;
   }
   // Count pending orders
   for (int i = 0; i < OrdersTotal(); i++)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol && ordInfo.Magic() == MagicNumber)
         {
            ENUM_ORDER_TYPE orderType = ordInfo.OrderType();
            if (orderType == ORDER_TYPE_BUY_LIMIT || orderType == ORDER_TYPE_BUY_STOP)
               pendingBuyOrders++;
            else if (orderType == ORDER_TYPE_SELL_LIMIT || orderType == ORDER_TYPE_SELL_STOP)
               pendingSellOrders++;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0, double lots = 0.0, double sl = 0.0, double tp = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(lots, _Symbol, currentTick.ask, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", lots);
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(lots, _Symbol, currentTick.bid, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", lots);
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(lots, price, _Symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", lots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(lots, price, _Symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", lots);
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
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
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
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown, "Tick=");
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

void CloseAllPositiveOrdersOfType(string tradeType)
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY && posProfit - (InpCommition * 2 * InpLots) > 0)
               {
                  trade.PositionClose(ticket);
               }
               else if (orderType == POSITION_TYPE_SELL && posProfit - (InpCommition * 2 * InpLots) > 0)
               {
                  trade.PositionClose(ticket);
               }
            }
         }
      }
   }
}

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference);
}

void DrawAnalytics()
{
   int m_chart_id = 0;
   int m_subwin = 0;
   int m_x = 20;
   int m_y = 20;
   int m_font_size = 12;
   color m_text_color = clrWhite;

   /*string mySpreadsheetName = "Spreadsheet_" + IntegerToString(m_chart_id) + ".csv";
   int myFileHandle = FileOpen(mySpreadsheetName, FILE_READ | FILE_WRITE | FILE_CSV);
   if (myFileHandle == INVALID_HANDLE)
   {
      Print("Failed to open file: ", mySpreadsheetName);
      return;
   }
   FileSeek(myFileHandle, 0, SEEK_END); // Move to the end of the file for appending
   FileWrite(myFileHandle, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), spread,
             lastPrice, (int)lastVolume, direction, (int)inlineVolume, (int)candleValue, totalTicks, totalBars);
   FileClose(myFileHandle);*/

   string prefix = "Dashboard_" + IntegerToString(m_chart_id) + "_";
   string m_spread_id = prefix + "Spread";
   string m_highestPrice_id = prefix + "HighestPrice";
   string m_lowestPrice_id = prefix + "LowestPrice";
   string m_highestVolume_id = prefix + "HighestVolume";
   string m_lowestVolume_id = prefix + "LowestVolume";
   string m_midOfPrices_id = prefix + "MidOfPrices";
   string m_sumOfVolumes_id = prefix + "SumOfVolumes";
   string m_midOfVolumes_id = prefix + "MidOfVolumes";
   string m_lastPrice_id = prefix + "LastPrice";
   string m_lastVolume_id = prefix + "LastVolume";
   string m_averageVolumeMovement_id = prefix + "AverageVolumeMovement";
   string m_direction_id = prefix + "Direction";
   string m_previousDirection_id = prefix + "PreviousDirection";
   string m_inlineVolume_id = prefix + "InlineVolume";
   string m_previousInlineVolume_id = prefix + "PreviousInlineVolume";
   string m_candleValue_id = prefix + "CandleValue";

   string m_midTickTime_id = prefix + "MidTickTime";
   string m_dayValue_id = prefix + "DayValue";
   string m_dayValuePrev_id = prefix + "DayValuePrev";
   string m_buyProfit_id = prefix + "BuyProfit";
   string m_sellProfit_id = prefix + "SellProfit";
   string m_buyOrders_id = prefix + "BuyOrders";
   string m_sellOrders_id = prefix + "SellOrders";
   string m_currentBuyProfitMax_id = prefix + "CurrentBuyProfitMax";
   string m_currentSellProfitMax_id = prefix + "CurrentSellProfitMax";
   string m_currentBuyProfitMin_id = prefix + "CurrentBuyProfitMin";
   string m_currentSellProfitMin_id = prefix + "CurrentSellProfitMin";
   string m_currentBuyProfitLastMax_id = prefix + "CurrentBuyProfitLastMax";
   string m_currentSellProfitLastMax_id = prefix + "CurrentSellProfitLastMax";
   string m_currentBuyProfitLastMin_id = prefix + "CurrentBuyProfitLastMin";
   string m_currentSellProfitLastMin_id = prefix + "CurrentSellProfitLastMin";
   string m_buyProfitLast_id = prefix + "BuyProfitLast";
   string m_sellProfitLast_id = prefix + "SellProfitLast";

   // Create background
   ObjectCreate(m_chart_id, prefix + "BG", OBJ_RECTANGLE_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XDISTANCE, m_x);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YDISTANCE, m_y);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XSIZE, 650);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YSIZE, 400);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_COLOR, clrSilver);

   // Create title
   ObjectCreate(m_chart_id, prefix + "Title", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_YDISTANCE, m_y + 10);
   ObjectSetString(m_chart_id, prefix + "Title", OBJPROP_TEXT, "Trading Dashboard");
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_FONTSIZE, m_font_size + 2);

   // Create data labels
   int y_offset = 40;
   int line_height = 20;

   // Spread
   ObjectCreate(m_chart_id, m_spread_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_spread_id, OBJPROP_TEXT, "Spread: ");

   ObjectCreate(m_chart_id, m_spread_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_spread_id + "_Value", OBJPROP_TEXT, DoubleToString(spread, 0) + " points");

   m_x = 300;     // Move to the right for the next column
   y_offset = 40; // Reset y offset for the next column
   // Day Value
   ObjectCreate(m_chart_id, m_dayValue_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValue_id, OBJPROP_TEXT, "Day Value: ");

   ObjectCreate(m_chart_id, m_dayValue_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValue_id + "_Value", OBJPROP_TEXT, DoubleToString(dayValue, 2));

   // Day Value Previous
   ObjectCreate(m_chart_id, m_dayValuePrev_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 1);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValuePrev_id, OBJPROP_TEXT, "Day Value Prev: ");

   ObjectCreate(m_chart_id, m_dayValuePrev_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 1);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_TEXT, DoubleToString(dayValuePrev == -99999 ? 0 : dayValuePrev, 2));

   // Buy Profit
   ObjectCreate(m_chart_id, m_buyProfit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfit_id, OBJPROP_TEXT, "Buy Profit: ");

   ObjectCreate(m_chart_id, m_buyProfit_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_TEXT, DoubleToString(buyProfit, 2));

   // Sell Profit
   ObjectCreate(m_chart_id, m_sellProfit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfit_id, OBJPROP_TEXT, "Sell Profit: ");

   ObjectCreate(m_chart_id, m_sellProfit_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_TEXT, DoubleToString(sellProfit, 2));

   // Buy Orders
   ObjectCreate(m_chart_id, m_buyOrders_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyOrders_id, OBJPROP_TEXT, "Buy Orders: ");

   ObjectCreate(m_chart_id, m_buyOrders_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_TEXT, IntegerToString(buyOrders));

   // Sell Orders
   ObjectCreate(m_chart_id, m_sellOrders_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellOrders_id, OBJPROP_TEXT, "Sell Orders: ");

   ObjectCreate(m_chart_id, m_sellOrders_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_TEXT, IntegerToString(sellOrders));

   // Current Buy Profit Max
   ObjectCreate(m_chart_id, m_currentBuyProfitMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_TEXT, "Current Buy Profit Max: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitMax == -99999 ? 0 : currentBuyProfitMax, 2));

   // Current Sell Profit Max
   ObjectCreate(m_chart_id, m_currentSellProfitMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMax_id, OBJPROP_TEXT, "Current Sell Profit Max: ");

   ObjectCreate(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitMax == -99999 ? 0 : currentSellProfitMax, 2));

   // Current Buy Profit Min
   ObjectCreate(m_chart_id, m_currentBuyProfitMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_TEXT, "Current Buy Profit Min: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitMin == 99999 ? 0 : currentBuyProfitMin, 2));

   // Current Sell Profit Min
   ObjectCreate(m_chart_id, m_currentSellProfitMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMin_id, OBJPROP_TEXT, "Current Sell Profit Min: ");

   ObjectCreate(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitMin == 99999 ? 0 : currentSellProfitMin, 2));

   // Current Buy Profit Last
   ObjectCreate(m_chart_id, m_buyProfitLast_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfitLast_id, OBJPROP_TEXT, "Current Buy Profit Last: ");

   ObjectCreate(m_chart_id, m_buyProfitLast_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_TEXT, DoubleToString(buyProfitLast == -99999 ? 0 : buyProfitLast, 2));

   // Current Sell Profit Last
   ObjectCreate(m_chart_id, m_sellProfitLast_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfitLast_id, OBJPROP_TEXT, "Current Sell Profit Last: ");

   ObjectCreate(m_chart_id, m_sellProfitLast_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_TEXT, DoubleToString(sellProfitLast == -99999 ? 0 : sellProfitLast, 2));

   // Current Buy Profit Max Last
   ObjectCreate(m_chart_id, m_currentBuyProfitLastMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_TEXT, "Current Buy Profit Max Last: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitLastMax == -99999 ? 0 : currentBuyProfitLastMax, 2));

   // Current Sell Profit Max Last
   ObjectCreate(m_chart_id, m_currentSellProfitLastMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_TEXT, "Current Sell Profit Max Last: ");

   ObjectCreate(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitLastMax == -99999 ? 0 : currentSellProfitLastMax, 2));

   // Current Buy Profit Min Last
   ObjectCreate(m_chart_id, m_currentBuyProfitLastMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_TEXT, "Current Buy Profit Min Last: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitLastMin == 99999 ? 0 : currentBuyProfitLastMin, 2));

   // Current Sell Profit Min Last
   ObjectCreate(m_chart_id, m_currentSellProfitLastMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_TEXT, "Current Sell Profit Min Last: ");

   ObjectCreate(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitLastMin == 99999 ? 0 : currentSellProfitLastMin, 2));
}