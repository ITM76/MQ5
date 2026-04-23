#include <Trade/AccountInfo.mqh>
#include <Trade/PositionInfo.mqh>
#include <Trade/Trade.mqh>

CTrade trade;
CPositionInfo posInfo;
CPositionInfo pos;

enum LotMode
{
   FixedLot = 0,
   RiskLot = 1,
   EquityLot = 2
};

enum ENUM_HOUR
{
   h00 = 0,
   h01 = 1,
   h02 = 2,
   h03 = 3,
   h04 = 4,
   h05 = 5,
   h06 = 6,
   h07 = 7,
   h08 = 8,
   h09 = 9,
   h10 = 10,
   h11 = 11,
   h12 = 12,
   h13 = 13,
   h14 = 14,
   h15 = 15,
   h16 = 16,
   h17 = 17,
   h18 = 18,
   h19 = 19,
   h20 = 20,
   h21 = 21,
   h22 = 22,
   h23 = 23
};
enum ENUM_MINUTE
{
   m00 = 0,
   m05 = 5,
   m10 = 10,
   m15 = 15,
   m20 = 20,
   m25 = 25,
   m30 = 30,
   m35 = 35,
   m40 = 40,
   m45 = 45,
   m50 = 50,
   m55 = 55
};

input string A1 = "Lot & Risk Settings";
input LotMode lotMode = RiskLot; // Lot Mode
input double lotValue = 1.0;
input int Stoploss = 200;
input int distance = 100;
input ulong magic_No = 123456;

//----Trailing Stop Settings
input string A2 = "Trailing Stop Settings";
input bool UseTrailing_Stop = true; // Use Trailing Stop
input double TrailStartPips = 50;
input double TrailStepPips = 100;
input double TrailSLPips = 100;

input string A3 = "Time Settings";
input bool UseTradingHours = false;      // Use Trading Hours
input ENUM_HOUR TradingHourStart = h15;  // Trading Hour Start
input ENUM_MINUTE TradingMinStart = m00; // Trading Minute Start
input ENUM_HOUR TradingHourEnd = h18;    // Trading Hour End
input ENUM_MINUTE TradingMinEnd = m30;   // Trading Minute End

input string A4 = "Indicator Settings";
input int FASTMA = 3;
input int SLOWMA = 8;
input int ADX_Period = 14;
input int ADXstrenth = 25;

input string A5 = "Day Target";
input double DailyProfitTarget = 200; // Daily Profit Target

int adxHandle;
int handle1;
int hendle2;
bool dailyTargetHit = false;
datetime dayStartTime;
double profitClosed = 0;

int OnInit()
{
   MqlDateTime dt;
   datetime current = TimeCurrent(); // Get current time
   string strTime = TimeToString(current);
   TimeToStruct(current, dt); // Fill structure with time components

   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;

   adxHandle = iADX(_Symbol, PERIOD_CURRENT, ADX_Period);
   handle1 = iMA(_Symbol, PERIOD_CURRENT, FASTMA, 0, MODE_SMA, PRICE_CLOSE);
   hendle2 = iMA(_Symbol, PERIOD_CURRENT, SLOWMA, 0, MODE_SMA, PRICE_CLOSE);
   profitClosed = CalcDailyClosedProfit();
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart
   TesterHideIndicators(true);

   return (INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   //---
}

void OnTick()
{
   trade.SetExpertMagicNumber(magic_No);

   CheckAndResetDailyCounters();

   if (dailyTargetHit)
   {
      Comment("Daily Target Hit: ", DoubleToString(DailyProfitTarget, 2), "\nNo further trades today.");
      return;
   }

   if (CheckDDailyTargetAndLock())
      return;

   if (UseTradingHours && !IsCurrentTimeInInterval(TradingHourStart, TradingMinStart, TradingHourEnd, TradingMinEnd))
   {
      return;
   }

   if (UseTrailing_Stop)
   {
      StepWiseTrailingStop();
      Mirror_SL_to_OppositePanding();
   }

   double adxValue = GetADX(0);
   string adxMessage = "ADX: " + DoubleToString(adxValue, 2) +
                       "\nRequired: " + DoubleToString(ADXstrenth, 2);
   adxMessage += (adxValue <= ADXstrenth) ? "Too Week" : "Strong";
   Comment(adxMessage);

   int Buyorder = CountMarketOrders(ORDER_TYPE_BUY);
   int Sellorder = CountMarketOrders(ORDER_TYPE_SELL);
   int buystop = CountPendingOrders(ORDER_TYPE_BUY_STOP);
   int sellstop = CountPendingOrders(ORDER_TYPE_SELL_STOP);

   double buyprice = SymbolInfoDouble(_Symbol, SYMBOL_ASK) + (distance * _Point);
   double sellprice = SymbolInfoDouble(_Symbol, SYMBOL_BID) - (distance * _Point);

   double fastma = GetFastMA(FASTMA, 0);
   double slowma = GetSlowMA(SLOWMA, 0);

   if (Buyorder == 0 && Sellorder == 0 && buystop == 0 && sellstop == 0 && adxValue > ADXstrenth)
   {
      if (fastma > slowma)
      {
         Open_Buystop(buyprice);
      }
      else if (fastma < slowma)
      {
         Open_Sellstop(sellprice);
      }

      double Ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double Bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double orderPrice = OrderGetDouble(ORDER_PRICE_OPEN);

      if (Buyorder == 0 && Sellorder == 0 && sellstop == 0 && Ask < orderPrice)
      {
         modifybuystop();
      }
      if (Buyorder == 0 && Sellorder == 0 && buystop == 0 && Bid > orderPrice)
      {
         modifysellstop();
      }
      double profitOpen = CalcOpenProfitByMagic();
      double profitDay = profitOpen + profitClosed;

      Comment(
          "\nMagic: ", magic_No,
          "\nOpen Profit: ", DoubleToString(profitOpen, 2),
          "\nClosed Profit: ", DoubleToString(profitClosed, 2),
          "\nDay Profit: ", DoubleToString(profitDay, 2),
          "\nDaily Target: ", DoubleToString(DailyProfitTarget, 2));
   }
}

void Open_Buystop(double Buy_price)
{
   double sl = Buy_price - (Stoploss * _Point);
   double lot = GetLotSize(lotMode, lotValue, Stoploss);

   if (!trade.BuyStop(lot, Buy_price, _Symbol, sl, 0, ORDER_TIME_DAY, 0, "Buy Stop Order"))
      Print("Failed to place Buy Stop order: ", trade.ResultRetcodeDescription());
   else
      Print("Buy Stop order placed at price: ", DoubleToString(Buy_price, _Digits));
}

void Open_Sellstop(double Sell_price)
{
   double sl = Sell_price + (Stoploss * _Point);
   double lot = GetLotSize(lotMode, lotValue, Stoploss);

   if (!trade.SellStop(lot, Sell_price, _Symbol, sl, 0, ORDER_TIME_DAY, 0, "Sell Stop Order"))
      Print("Failed to place Sell Stop order: ", trade.ResultRetcodeDescription());
   else
      Print("Sell Stop order placed at price: ", DoubleToString(Sell_price, _Digits));
}

int CountMarketOrders(int type)
{
   int count = 0;
   for (int i = 0; i < PositionsTotal(); i += 1)
   {
      if (PositionGetSymbol(i) == _Symbol && (int)PositionGetInteger(POSITION_TYPE) == type && (magic_No == 0 || PositionGetInteger(POSITION_MAGIC) == magic_No))
      {
         count += 1;
      }
   }
   return count;
}

int CountPendingOrders(int type)
{
   int count = 0;
   for (int i = 0; i < OrdersTotal(); i += 1)
   {
      if (OrderGetTicket(i) && OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_TYPE) == type && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
      {
         count += 1;
      }
   }
   return count;
}

void StepWiseTrailingStop()
{
   int total = PositionsTotal();
   for (int i = total - 1; i >= 0; i -= 1)
   {
      if (!posInfo.SelectByIndex(i))
         continue;
      if (posInfo.Symbol() != _Symbol || (magic_No != 0 && posInfo.Magic() != magic_No))
         continue;

      bool isBuy = (int)posInfo.Type() == POSITION_TYPE_BUY;
      double entryPrice = posInfo.PriceOpen();
      double currentPrice = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);

      double profitPips = isBuy ? (currentPrice - entryPrice) / _Point : (entryPrice - currentPrice) / _Point;

      if (profitPips < TrailStartPips)
         continue;

      double desiredSL = isBuy ? currentPrice - (TrailSLPips * _Point) : currentPrice + (TrailSLPips * _Point);
      double currentSL = posInfo.StopLoss();

      if (isBuy)
      {
         if (desiredSL <= currentSL)
            continue;
      }
      else
      {
         if (desiredSL >= currentSL && currentSL != 0.0)
            continue;
      }

      double slMoveDistance = isBuy ? (desiredSL - currentSL) / _Point : (currentSL - desiredSL) / _Point;
      if (slMoveDistance >= TrailStepPips || currentSL == 0.0)
      {
         desiredSL = NormalizeDouble(desiredSL, _Digits);

         double stopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
         if (isBuy && (currentPrice - desiredSL) < stopLevel)
         {
            Print("Cannot move SL for BUY position due to stop level constraint.");
            continue;
         }
         else if (!isBuy && (desiredSL - currentPrice) < stopLevel)
         {
            Print("Cannot move SL for SELL position due to stop level constraint.");
            continue;
         }

         if (!trade.PositionModify(posInfo.Ticket(), desiredSL, posInfo.TakeProfit()))
         {
            Print("Failed to modify SL for position ", posInfo.Ticket(), ": ", trade.ResultRetcodeDescription());
         }
         else
         {
            Print("Modified SL for position ", posInfo.Ticket(), " to ", DoubleToString(desiredSL, _Digits));
         }
      }
   }
}

void Mirror_SL_to_OppositePanding()
{
   if (CountMarketOrders(ORDER_TYPE_BUY) > 0)
   {
      double buy_sl = 0.0,
             lot = GetLotSize(lotMode, lotValue, Stoploss);
      for (int i = PositionsTotal() - 1; i >= 0; i -= 1)
      {
         if (posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && (int)posInfo.Type() == POSITION_TYPE_BUY && (magic_No == 0 || posInfo.Magic() == magic_No))
         {
            buy_sl = posInfo.StopLoss();
            break;
         }
      }

      if (buy_sl == 0.0)
         return;

      bool found = false;
      for (int j = OrdersTotal() - 1; j >= 0; j -= 1)
      {
         ulong ticket = OrderGetTicket(j);
         if (!ticket)
            continue;
         if (OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_SELL_STOP && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
         {
            found = true;
            double oldPrice = OrderGetDouble(ORDER_PRICE_OPEN);
            if (MathAbs(oldPrice - buy_sl) > (_Point * 5))
            {
               double sl = buy_sl + (Stoploss * _Point);
               ModifyPendingOrderToPrice(ticket, buy_sl, sl, 0);
            }
         }
      }

      if (!found)
      {
         double sl = buy_sl + (Stoploss * _Point);
         trade.SellStop(lot, buy_sl, _Symbol, sl, 0, ORDER_TIME_DAY, 0, "Sell Stop Order");
      }
   }

   if (CountMarketOrders(ORDER_TYPE_SELL) > 0)
   {
      double sell_sl = 0.0,
             lot = GetLotSize(lotMode, lotValue, Stoploss);
      for (int i = PositionsTotal() - 1; i >= 0; i -= 1)
      {
         if (posInfo.SelectByIndex(i) && posInfo.Symbol() == _Symbol && (int)posInfo.Type() == POSITION_TYPE_SELL && (magic_No == 0 || posInfo.Magic() == magic_No))
         {
            sell_sl = posInfo.StopLoss();
            break;
         }
      }

      if (sell_sl == 0.0)
         return;

      bool found = false;
      for (int j = OrdersTotal() - 1; j >= 0; j -= 1)
      {
         ulong ticket = OrderGetTicket(j);
         if (!ticket)
            continue;
         if (OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_BUY_STOP && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
         {
            found = true;
            double oldPrice = OrderGetDouble(ORDER_PRICE_OPEN);
            if (MathAbs(oldPrice - sell_sl) > (_Point * 5))
            {
               double sl = sell_sl - (Stoploss * _Point);
               ModifyPendingOrderToPrice(ticket, sell_sl, sl, 0);
            }
         }
      }

      if (!found)
      {
         double sl = sell_sl - (Stoploss * _Point);
         trade.BuyStop(lot, sell_sl, _Symbol, sl, 0, ORDER_TIME_DAY, 0, "Buy Stop Order");
      }
   }
}

bool ModifyPendingOrderToPrice(ulong ticket, double newPrice, double sl, double tp)
{
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);

   request.action = TRADE_ACTION_MODIFY;
   request.order = ticket;
   request.price = NormalizeDouble(newPrice, _Digits);
   request.sl = NormalizeDouble(sl, _Digits);
   request.tp = NormalizeDouble(tp, _Digits);
   request.symbol = _Symbol;

   if (!OrderSend(request, result) || result.retcode != TRADE_RETCODE_DONE)
   {
      Print("Failed to modify pending order ", ticket, ": ", trade.ResultRetcodeDescription());
      return false;
   }

   return true;
}

double GetFastMA(int period, int shift)
{
   double value[];
   if (CopyBuffer(handle1, 0, shift, 1, value) > 0)
   {
      return value[0];
   }
   return 0.0;
}

double GetSlowMA(int period, int shift)
{
   double value[];
   if (CopyBuffer(hendle2, 0, shift, 1, value) > 0)
   {
      return value[0];
   }
   return 0.0;
}

double GetADX(int shift)
{
   double value[];
   if (CopyBuffer(adxHandle, 0, shift, 1, value) > 0)
   {
      return value[0];
   }
   return 0.0;
}

void modifybuystop()
{
   double predefinedDistance = distance * _Point;
   double stopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for (int i = 0; i < OrdersTotal(); i += 1)
   {
      ulong ticket = OrderGetTicket(i);
      if (OrderSelect(ticket))
      {
         if (OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_BUY_STOP && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
         {
            double currentPrice = OrderGetDouble(ORDER_PRICE_OPEN);
            double newPrice = ask + predefinedDistance;
            if (newPrice < currentPrice && (newPrice - ask) >= stopLevel)
            {
               double newSL = newPrice - (Stoploss * _Point);
               if (trade.OrderModify(ticket, newPrice, newSL, 0, ORDER_TIME_GTC, 0))
               {
                  Print("Buy Stop order modified to new price: ", DoubleToString(newPrice, _Digits));
               }
               else
               {
                  Print("Failed to modify Buy Stop order: ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

void modifysellstop()
{
   double predefinedDistance = distance * _Point;
   double stopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   for (int i = 0; i < OrdersTotal(); i += 1)
   {
      ulong ticket = OrderGetTicket(i);
      if (OrderSelect(ticket))
      {
         if (OrderGetString(ORDER_SYMBOL) == _Symbol && (int)OrderGetInteger(ORDER_TYPE) == ORDER_TYPE_SELL_STOP && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
         {
            double currentPrice = OrderGetDouble(ORDER_PRICE_OPEN);
            double newPrice = bid - predefinedDistance;
            if (newPrice > currentPrice && (bid - newPrice) >= stopLevel)
            {
               double newSL = newPrice + (Stoploss * _Point);
               if (trade.OrderModify(ticket, newPrice, newSL, 0, ORDER_TIME_GTC, 0))
               {
                  Print("Sell Stop order modified to new price: ", DoubleToString(newPrice, _Digits));
               }
               else
               {
                  Print("Failed to modify Sell Stop order: ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

double CalcDailyClosedProfit()
{
   double profit = 0.0;

   MqlDateTime dt;
   datetime current = TimeCurrent(); // Get current time
   string strTime = TimeToString(current);
   TimeToStruct(current, dt); // Fill structure with time components

   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;
   datetime timeDayStart = StructToTime(dt);
   HistorySelect(timeDayStart, TimeCurrent() + 100);

   for (int i = HistoryDealsTotal() - 1; i >= 0; i -= 1)
   {
      ulong dealTicket = HistoryDealGetTicket(i);
      int entry = (int)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
      long magic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);

      if (entry == DEAL_ENTRY_OUT && (magic_No == 0 || magic == magic_No))
      {
         double dealProfit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
         double dealCommission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
         profit += dealCommission + dealProfit;
      }
   }
   return profit;
}

double CalcOpenProfitByMagic()
{
   double profit = 0.0;
   for (int i = 0; i < PositionsTotal(); i += 1)
   {
      if (pos.SelectByIndex(i))
      {
         if (pos.Symbol() == _Symbol && (magic_No == 0 || pos.Magic() == magic_No))
         {
            profit += PositionGetDouble(POSITION_PROFIT);
         }
      }
   }
   return profit;
}

void onTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if (trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      profitClosed = CalcDailyClosedProfit();
   }
}

void CheckAndResetDailyCounters()
{
   MqlDateTime dt;
   datetime current = TimeCurrent(); // Get current time
   string strTime = TimeToString(current);
   TimeToStruct(current, dt); // Fill structure with time components

   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;
   datetime timeDayStart = StructToTime(dt);

   if (dayStartTime != timeDayStart)
   {
      dayStartTime = timeDayStart;
      profitClosed = CalcDailyClosedProfit();
      dailyTargetHit = false;
      Print("New day detected. Daily counters reset.");
   }
}

void CloseAllOrdersByMagic()
{
   for (int i = PositionsTotal() - 1; i >= 0; i -= 1)
   {
      if (pos.SelectByIndex(i))
      {
         if (pos.Symbol() == _Symbol && (magic_No == 0 || pos.Magic() == magic_No))
         {
            if (!trade.PositionClose(pos.Ticket()))
            {
               Print("Failed to close position ", pos.Ticket(), ": ", trade.ResultRetcodeDescription());
            }
            else
            {
               Print("Closed position ", pos.Ticket());
            }
         }
      }
   }

   for (int j = OrdersTotal() - 1; j >= 0; j -= 1)
   {
      ulong ticket = OrderGetTicket(j);
      if (OrderSelect(ticket))
      {
         if (OrderGetString(ORDER_SYMBOL) == _Symbol && (magic_No == 0 || OrderGetInteger(ORDER_MAGIC) == magic_No))
         {
            if (!trade.OrderDelete(ticket))
            {
               Print("Failed to delete pending order ", ticket, ": ", trade.ResultRetcodeDescription());
            }
            else
            {
               Print("Deleted pending order ", ticket);
            }
         }
      }
   }
}

bool CheckDDailyTargetAndLock()
{
   double profitOpen = CalcOpenProfitByMagic();
   double profitDay = profitOpen + profitClosed;

   if (DailyProfitTarget > 0 && profitDay >= DailyProfitTarget)
   {
      dailyTargetHit = true;
      CloseAllOrdersByMagic();
      Print("Daily profit target reached. All positions and orders closed.");

      return true;
   }
   return false;
}

double GetLotSize(LotMode mode, double riskPercent, int slPoints)
{
   double lot = 0.01;
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double ticketValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   switch (mode)
   {
   case FixedLot:
      lot = riskPercent;
      break;
   case RiskLot:
      if (ticketValue > 0 && tickSize > 0 && slPoints > 0)
      {
         double riskAmount = equity * (riskPercent / 100.0);
         lot = riskAmount / (slPoints * (ticketValue / tickSize));
      }
      break;
   case EquityLot:
      lot = (equity * (riskPercent / 100.0)); // Assuming $10,000 per lot
      break;
   }

   lot = MathMax(minLot, MathMin(maxLot, lot));
   lot = NormalizeDouble(MathFloor(lot / lotStep) * lotStep, (int)MathLog10(1.0 / lotStep));
   return lot;
}

bool IsCurrentTimeInInterval(ENUM_HOUR startHour, ENUM_MINUTE startMinute, ENUM_HOUR endHour, ENUM_MINUTE endMinute)
{
   MqlDateTime dt;
   datetime current = TimeCurrent(); // Get current time
   TimeToStruct(current, dt);        // Fill structure with time components

   int startTotalMinutes = (int)startHour * 60 + (int)startMinute;
   int endTotalMinutes = (int)endHour * 60 + (int)endMinute;
   int currentTotalMinutes = dt.hour * 60 + dt.min;

   if (startTotalMinutes <= endTotalMinutes)
   {
      return (currentTotalMinutes >= startTotalMinutes && currentTotalMinutes <= endTotalMinutes);
   }
   else
   {
      return (currentTotalMinutes >= startTotalMinutes || currentTotalMinutes <= endTotalMinutes);
   }
}

int Hour()
{
   MqlDateTime dt;
   datetime current = TimeCurrent(); // Get current time
   TimeToStruct(current, dt);        // Fill structure with time components
   return (dt.hour);
}