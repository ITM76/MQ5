//+------------------------------------------------------------------+
//| MR CAPFREE MT5.mq5                                              |
//| Copyright 2025, MetaQuotes Software Corp.                       |
//| https://www.mql5.com                                             |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, MetaQuotes Software Corp."
#property link "https://www.mql5.com"
#property version "1.00"

// Enum for lot type calculation
enum enumLotType
{
   Fixed_Lots = 0,        // Fixed Lots
   Pct_of_Balance = 1,    // % of Balance
   Pct_of_Equity = 2,     // % of Equity
   Pct_of_Free_Margin = 3 // % of Free Margin
};

//--- Input Parameters
input string GeneralSettings = "=================="; // GENERAL SETTINGS
input int InpMagic = 12345;                          // Magic Number
input int Slippage = 1;                              // Slippage

input string TimeSettings = "=================="; // Time Settings
input int StartHour = 16;                         // START TRADING HOUR
input int EndHour = 22;                           // End Trading Hour
input int Secs = 60;                              // ORDER MODIFICATIONS

input string MoneyManagement = "=================="; // MONEY MANAGEMENT
input enumLotType LotType = Fixed_Lots;              // Type of Lotsize calculation
input double FixedLot = 0.01;                        // Fixed Lots
input double RiskPercent = 0.5;                      // Risk per MM

input string TradeSettings = "=================="; // TRADE SETTINGS IN POINTS
input double Delta = 0.5;                          // ORDER DISTANCE
input double MaxDistance = 7;                      // THETA (Max order distance)
input double Stop = 10;                            // Stop Loss Size
input double MaxTrailing = 4;                      // COS (start of trailing stop)
input int MaxSpread = 20;                          // Max spread Limit

//--- Global Variables
double DeltaX = 0;
double MinOrderDistance = 0.5;
double MaxTrailingLimit = 7.5;
double OrderModificationFactor = 3;
int TickCounter = 0;
double PriceToPipRatio = 0;
double BaseTrailingStop = 0;
double TrailingStopBuffer = 0;
double TrailingStopIncrement = 0;
double TrailingStopThreshold = 0;
long AccountLeverageValue = 0;
double LotStepSize = 0;
double MaxLotSize = 0;
double MinLotSize = 0;
double MarginPerMinLot = 0;
double MinStopDistance = 0;
int BrokerStopLevel = 0;
double MinFreezeDistance = 0;
int BrokerFreezeLevel = 0;
double CurrentSpread = 0;
double AverageSpread = 0;
int EAModeFlag = 0;
int SpreadArraySize = 0;
int DefaultSpreadPeriod = 30;
double MaxAllowedSpread = 0;
double CalculatedLotSize = 0;
double CommissionPerPip = 0;
int SpreadMultiplier = 0;
double AdjustedOrderDistance = 0;
double MinOrderModification = 0;
double TrailingStopActive = 0;
double TrailingStopMax = 0;
double MaxOrderPlacementDistance = 0;
double OrderPlacementStep = 0;
double CalculatedStopLoss = 0;
double CurrentBuySL = 0;
string OrderCommentText = "Gasper";
datetime LastBuyOrderTime = 0;
double CurrentSellSL = 0;
datetime LastSellOrderTime = 0;
int OrderCheckFrequency = 2;
int SpreadCalculationMethod = 1;
bool EnableTrading = false;
double SpreadHistoryArray[];
datetime LastOrderTime = 0;
int MinOrderInterval = 0;

// For tracking pending orders in MT5
ulong buyStopTicket = 0;
ulong sellStopTicket = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Set chart properties
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   // Initialize variables
   DeltaX = Delta;
   if (MinOrderDistance > Delta)
   {
      DeltaX = MinOrderDistance + 0.1;
   }

   if (MaxTrailing > MaxTrailingLimit)
   {
      MaxTrailingLimit = MaxTrailing + 0.1;
   }

   if (OrderModificationFactor < 1)
   {
      OrderModificationFactor = 1;
   }

   TickCounter = 0;
   PriceToPipRatio = 0;
   BaseTrailingStop = TrailingStopBuffer;
   TrailingStopIncrement = TrailingStopThreshold;

   // Get account information
   AccountLeverageValue = AccountInfoInteger(ACCOUNT_LEVERAGE);

   // Get symbol properties
   LotStepSize = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   MaxLotSize = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   MinLotSize = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   // Calculate margin requirements
   double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   MarginPerMinLot = (MinLotSize * contractSize) / AccountLeverageValue;

   // Get broker restrictions
   BrokerStopLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   MinStopDistance = 0;
   if (BrokerStopLevel > 0)
      MinStopDistance = (BrokerStopLevel + 1) * _Point;

   BrokerFreezeLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   MinFreezeDistance = 0;
   if (BrokerFreezeLevel > 0)
      MinFreezeDistance = (BrokerFreezeLevel + 1) * _Point;

   if (BrokerStopLevel > 0 || BrokerFreezeLevel > 0)
   {
      Comment("WARNING: Broker has stop levels > 0");
   }

   // Initialize spread tracking
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   CurrentSpread = NormalizeDouble(ask - bid, _Digits);
   AverageSpread = CurrentSpread;

   SpreadArraySize = (EAModeFlag == 0) ? DefaultSpreadPeriod : 3;
   ArrayResize(SpreadHistoryArray, SpreadArraySize);
   ArrayInitialize(SpreadHistoryArray, CurrentSpread);

   MaxAllowedSpread = NormalizeDouble(MaxSpread * _Point, _Digits);

   Print("MR CAPFREE EA initialized successfully for MT5");
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Comment("");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   datetime CurrentTime = TimeCurrent();
   int PendingBuyCount = 0;
   int PendingSellCount = 0;
   int OpenBuyCount = 0;
   int OpenSellCount = 0;
   int TotalBuyCount = 0;
   int TotalSellCount = 0;
   double BuyOrdersPriceSum = 0;
   double BuyOrdersLotSum = 0;
   double SellOrdersPriceSum = 0;
   double SellOrdersLotSum = 0;
   double AverageBuyPrice = 0;
   double AverageSellPrice = 0;
   double LowestBuyPrice = 99999;
   double HighestSellPrice = 0;

   TickCounter++;

   // Calculate price to pip ratio from history (MT5 version)
   if (PriceToPipRatio == 0)
   {
      CalculatePriceToPipRatio();
   }

   // Update spread history
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double newSpread = NormalizeDouble(ask - bid, _Digits);

   // Shift array and add new spread
   for (int i = 0; i < SpreadArraySize - 1; i++)
   {
      SpreadHistoryArray[i] = SpreadHistoryArray[i + 1];
   }
   SpreadHistoryArray[SpreadArraySize - 1] = newSpread;

   // Calculate average spread
   double sum = 0;
   for (int i = 0; i < SpreadArraySize; i++)
   {
      sum += SpreadHistoryArray[i];
   }
   CurrentSpread = sum / SpreadArraySize;

   // Calculate average spread including commission
   AverageSpread = MathMax(SpreadMultiplier * _Point, CurrentSpread + CommissionPerPip);

   // Calculate order distances
   AdjustedOrderDistance = MathMax(AverageSpread * Delta, MinStopDistance);
   MinOrderModification = MathMax(AverageSpread * MinOrderDistance, MinFreezeDistance);

   // Calculate trailing stop values
   TrailingStopActive = AverageSpread * MaxTrailing;
   TrailingStopMax = AverageSpread * MaxTrailingLimit;
   MaxOrderPlacementDistance = AverageSpread * MaxDistance;
   OrderPlacementStep = MinOrderModification / OrderModificationFactor;
   CalculatedStopLoss = MathMax(AverageSpread * Stop, MinStopDistance);

   // Count positions and pending orders
   CountPositionsAndOrders(OpenBuyCount, OpenSellCount, PendingBuyCount, PendingSellCount,
                           TotalBuyCount, TotalSellCount, BuyOrdersPriceSum, BuyOrdersLotSum,
                           SellOrdersPriceSum, SellOrdersLotSum, LowestBuyPrice, HighestSellPrice,
                           AverageBuyPrice, AverageSellPrice);

   // Get current hour for time filtering
   MqlDateTime dt;
   TimeCurrent(dt);
   int hour = dt.hour;

   // Process pending orders
   ProcessPendingOrders(CurrentTime, hour, ask, bid, OpenBuyCount, OpenSellCount,
                        AverageBuyPrice, AverageSellPrice);

   // Process open positions for trailing stops
   ProcessTrailingStops(ask, bid);

   // Place new buy stop order if needed
   if (((OrderModificationFactor > 1 && TotalBuyCount < 1) || OpenBuyCount < 1) && PendingBuyCount < 1)
   {
      PlaceBuyStopOrder(CurrentTime, hour, ask, bid, OpenBuyCount);
   }

   // Place new sell stop order if needed
   if (((OrderModificationFactor > 1 && TotalSellCount < 1) || OpenSellCount < 1) && PendingSellCount < 1)
   {
      PlaceSellStopOrder(CurrentTime, hour, ask, bid, OpenSellCount);
   }
}

//+------------------------------------------------------------------+
//| Calculate price to pip ratio from history                       |
//+------------------------------------------------------------------+
void CalculatePriceToPipRatio()
{
   HistorySelect(0, TimeCurrent());
   int totalHistory = HistoryDealsTotal();

   for (int i = totalHistory - 1; i >= 0; i--)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if (ticket > 0)
      {
         string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
         if (symbol != _Symbol)
            continue;

         double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
         if (profit == 0)
            continue;

         ENUM_DEAL_TYPE dealType = (ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE);
         if (dealType != DEAL_TYPE_BUY && dealType != DEAL_TYPE_SELL)
            continue;

         double entryPrice = HistoryDealGetDouble(ticket, DEAL_PRICE);
         double commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);

         // Simplified calculation - in practice you'd need to match entry/exit pairs
         PriceToPipRatio = MathAbs(profit / 10); // Rough estimate
         CommissionPerPip = commission / PriceToPipRatio;
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| Count positions and orders                                       |
//+------------------------------------------------------------------+
void CountPositionsAndOrders(int &OpenBuyCount, int &OpenSellCount,
                             int &PendingBuyCount, int &PendingSellCount,
                             int &TotalBuyCount, int &TotalSellCount,
                             double &BuyOrdersPriceSum, double &BuyOrdersLotSum,
                             double &SellOrdersPriceSum, double &SellOrdersLotSum,
                             double &LowestBuyPrice, double &HighestSellPrice,
                             double &AverageBuyPrice, double &AverageSellPrice)
{
   // Count positions (open trades)
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionSelectByTicket(ticket))
      {
         if (PositionGetString(POSITION_SYMBOL) == _Symbol &&
             PositionGetInteger(POSITION_MAGIC) == InpMagic)
         {
            double price = PositionGetDouble(POSITION_PRICE_OPEN);
            double lots = PositionGetDouble(POSITION_VOLUME);
            double sl = PositionGetDouble(POSITION_SL);

            ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

            if (type == POSITION_TYPE_BUY)
            {
               OpenBuyCount++;
               if (sl == 0 || (sl > 0 && sl < price))
                  TotalBuyCount++;
               CurrentBuySL = sl;
               BuyOrdersPriceSum += price * lots;
               BuyOrdersLotSum += lots;
               if (price < LowestBuyPrice)
                  LowestBuyPrice = price;
            }
            else if (type == POSITION_TYPE_SELL)
            {
               OpenSellCount++;
               if (sl == 0 || (sl > 0 && sl > price))
                  TotalSellCount++;
               CurrentSellSL = sl;
               SellOrdersPriceSum += price * lots;
               SellOrdersLotSum += lots;
               if (price > HighestSellPrice)
                  HighestSellPrice = price;
            }
         }
      }
   }

   // Count pending orders
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if (ticket > 0 && OrderSelect(ticket))
      {
         if (OrderGetString(ORDER_SYMBOL) == _Symbol &&
             OrderGetInteger(ORDER_MAGIC) == InpMagic)
         {
            ENUM_ORDER_TYPE type = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);

            if (type == ORDER_TYPE_BUY_STOP)
            {
               PendingBuyCount++;
               TotalBuyCount++;
               buyStopTicket = ticket;
            }
            else if (type == ORDER_TYPE_SELL_STOP)
            {
               PendingSellCount++;
               TotalSellCount++;
               sellStopTicket = ticket;
            }
         }
      }
   }

   // Calculate average prices
   if (BuyOrdersLotSum > 0)
   {
      AverageBuyPrice = NormalizeDouble(BuyOrdersPriceSum / BuyOrdersLotSum, _Digits);
   }
   if (SellOrdersLotSum > 0)
   {
      AverageSellPrice = NormalizeDouble(SellOrdersPriceSum / SellOrdersLotSum, _Digits);
   }
}

//+------------------------------------------------------------------+
//| Process pending orders                                           |
//+------------------------------------------------------------------+
void ProcessPendingOrders(datetime CurrentTime, int hour, double ask, double bid,
                          int OpenBuyCount, int OpenSellCount,
                          double AverageBuyPrice, double AverageSellPrice)
{
   // Process buy stop orders
   if (buyStopTicket > 0 && OrderSelect(buyStopTicket))
   {
      bool allowTrade = (hour >= StartHour && hour <= EndHour);
      double openPrice = OrderGetDouble(ORDER_PRICE_OPEN);
      double sl = OrderGetDouble(ORDER_SL);
      double tp = OrderGetDouble(ORDER_TP);
      double lots = OrderGetDouble(ORDER_VOLUME_CURRENT);

      if (AverageSpread > MaxAllowedSpread || !allowTrade)
      {
         OrderDelete(buyStopTicket);
         buyStopTicket = 0;
         return;
      }

      int timeDiff = (int)(CurrentTime - LastBuyOrderTime);
      bool needsModification = (timeDiff > Secs) ||
                               (TickCounter % OrderCheckFrequency == 0 &&
                                ((OpenBuyCount < 1 && (openPrice - ask) < MinOrderModification) ||
                                 (openPrice - ask) < OrderPlacementStep ||
                                 (openPrice - ask) > MaxOrderPlacementDistance));

      if (needsModification)
      {
         double distance = AdjustedOrderDistance;
         if (OpenBuyCount > 0)
            distance /= OrderModificationFactor;
         distance = MathMax(distance, MinStopDistance);

         double modifiedPrice = NormalizeDouble(ask + distance, _Digits);
         double modifiedSl = (OpenBuyCount > 0) ? CurrentBuySL : NormalizeDouble(modifiedPrice - CalculatedStopLoss, _Digits);

         if ((OpenBuyCount == 0 || modifiedPrice > AverageBuyPrice) &&
             modifiedPrice != openPrice &&
             (openPrice - ask) > MinFreezeDistance)
         {
            ModifyOrder(buyStopTicket, modifiedPrice, modifiedSl, tp);
            LastBuyOrderTime = CurrentTime;
         }
      }
   }

   // Process sell stop orders
   if (sellStopTicket > 0 && OrderSelect(sellStopTicket))
   {
      bool allowTrade = (hour >= StartHour && hour <= EndHour);
      double openPrice = OrderGetDouble(ORDER_PRICE_OPEN);
      double sl = OrderGetDouble(ORDER_SL);
      double tp = OrderGetDouble(ORDER_TP);
      double lots = OrderGetDouble(ORDER_VOLUME_CURRENT);

      if (AverageSpread > MaxAllowedSpread || !allowTrade)
      {
         OrderDelete(sellStopTicket);
         sellStopTicket = 0;
         return;
      }

      int timeDiff = (int)(CurrentTime - LastSellOrderTime);
      bool needsModification = (timeDiff > Secs) ||
                               (TickCounter % OrderCheckFrequency == 0 &&
                                ((OpenSellCount < 1 && (bid - openPrice) < MinOrderModification) ||
                                 (bid - openPrice) < OrderPlacementStep ||
                                 (bid - openPrice) > MaxOrderPlacementDistance));

      if (needsModification)
      {
         double distance = AdjustedOrderDistance;
         if (OpenSellCount > 0)
            distance /= OrderModificationFactor;
         distance = MathMax(distance, MinStopDistance);

         double modifiedPrice = NormalizeDouble(bid - distance, _Digits);
         double modifiedSl = (OpenSellCount > 0) ? CurrentSellSL : NormalizeDouble(modifiedPrice + CalculatedStopLoss, _Digits);

         if ((OpenSellCount == 0 || modifiedPrice < AverageSellPrice) &&
             modifiedPrice != openPrice &&
             (bid - openPrice) > MinFreezeDistance)
         {
            ModifyOrder(sellStopTicket, modifiedPrice, modifiedSl, tp);
            LastSellOrderTime = CurrentTime;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Process trailing stops for open positions                        |
//+------------------------------------------------------------------+
void ProcessTrailingStops(double ask, double bid)
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionSelectByTicket(ticket))
      {
         if (PositionGetString(POSITION_SYMBOL) != _Symbol ||
             PositionGetInteger(POSITION_MAGIC) != InpMagic)
            continue;

         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double sl = PositionGetDouble(POSITION_SL);
         double tp = PositionGetDouble(POSITION_TP);

         ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

         // Process Buy Positions
         if (type == POSITION_TYPE_BUY)
         {
            double priceMove = MathMax(bid - openPrice + CommissionPerPip, 0);
            double trailDist = CalculateTrailingStop(priceMove, MinStopDistance,
                                                     TrailingStopActive, BaseTrailingStop,
                                                     TrailingStopMax);
            double modifiedSl = NormalizeDouble(bid - trailDist, _Digits);
            double triggerLevel = openPrice + CommissionPerPip + TrailingStopIncrement;

            if ((bid - triggerLevel) > trailDist &&
                (sl == 0 || (bid - sl) > trailDist) &&
                modifiedSl != sl)
            {
               ModifyPosition(ticket, modifiedSl, tp);
            }
         }
         // Process Sell Positions
         else if (type == POSITION_TYPE_SELL)
         {
            double priceMove = MathMax(openPrice - ask - CommissionPerPip, 0);
            double trailDist = CalculateTrailingStop(priceMove, MinStopDistance,
                                                     TrailingStopActive, BaseTrailingStop,
                                                     TrailingStopMax);
            double modifiedSl = NormalizeDouble(ask + trailDist, _Digits);
            double triggerLevel = openPrice - CommissionPerPip - TrailingStopIncrement;

            if ((triggerLevel - ask) > trailDist &&
                (sl == 0 || (sl - ask) > trailDist) &&
                modifiedSl != sl)
            {
               ModifyPosition(ticket, modifiedSl, tp);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Place buy stop order                                             |
//+------------------------------------------------------------------+
void PlaceBuyStopOrder(datetime CurrentTime, int hour, double ask, double bid, int OpenBuyCount)
{
   bool spreadOK = (AverageSpread <= MaxAllowedSpread);
   bool timeOK = (hour >= StartHour && hour <= EndHour);

   if (spreadOK && timeOK && (CurrentTime - LastOrderTime) > MinOrderInterval && EAModeFlag == 0)
   {
      // Calculate lot size
      if (LotType == Fixed_Lots)
      {
         CalculatedLotSize = MathCeil(FixedLot / LotStepSize) * LotStepSize;
         CalculatedLotSize = MathMax(CalculatedLotSize, MinLotSize);
      }
      else if (LotType > Fixed_Lots)
      {
         CalculatedLotSize = CalcLots(CalculatedStopLoss);
      }

      // Check margin requirement
      double marginRequired = MarginPerMinLot * (CalculatedLotSize / MinLotSize);
      if (AccountInfoDouble(ACCOUNT_MARGIN_FREE) > marginRequired)
      {
         double orderDist = MathMax(MathMax(AdjustedOrderDistance, MinFreezeDistance), MinStopDistance);
         double orderPrice = NormalizeDouble(ask + orderDist, _Digits);
         double orderSL = (OpenBuyCount > 0) ? CurrentBuySL : NormalizeDouble(orderPrice - CalculatedStopLoss, _Digits);

         buyStopTicket = SendOrder(ORDER_TYPE_BUY_STOP, CalculatedLotSize, orderPrice,
                                   orderSL, 0, OrderCommentText);

         if (buyStopTicket > 0)
         {
            LastBuyOrderTime = CurrentTime;
            LastOrderTime = CurrentTime;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Place sell stop order                                            |
//+------------------------------------------------------------------+
void PlaceSellStopOrder(datetime CurrentTime, int hour, double ask, double bid, int OpenSellCount)
{
   bool spreadOK = (AverageSpread <= MaxAllowedSpread);
   bool timeOK = (hour >= StartHour && hour <= EndHour);

   if (spreadOK && timeOK && (CurrentTime - LastOrderTime) > MinOrderInterval && EAModeFlag == 0)
   {
      // Calculate lot size
      if (LotType == Fixed_Lots)
      {
         CalculatedLotSize = MathCeil(FixedLot / LotStepSize) * LotStepSize;
         CalculatedLotSize = MathMax(CalculatedLotSize, MinLotSize);
      }
      else if (LotType > Fixed_Lots)
      {
         CalculatedLotSize = CalcLots(CalculatedStopLoss);
      }

      // Check margin requirement
      double marginRequired = MarginPerMinLot * (CalculatedLotSize / MinLotSize);
      if (AccountInfoDouble(ACCOUNT_MARGIN_FREE) > marginRequired)
      {
         double orderDist = MathMax(MathMax(AdjustedOrderDistance, MinFreezeDistance), MinStopDistance);
         double orderPrice = NormalizeDouble(bid - orderDist, _Digits);
         double orderSL = (OpenSellCount > 0) ? CurrentSellSL : NormalizeDouble(orderPrice + CalculatedStopLoss, _Digits);

         sellStopTicket = SendOrder(ORDER_TYPE_SELL_STOP, CalculatedLotSize, orderPrice,
                                    orderSL, 0, OrderCommentText);

         if (sellStopTicket > 0)
         {
            LastSellOrderTime = CurrentTime;
            LastOrderTime = CurrentTime;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Send order                                                       |
//+------------------------------------------------------------------+
ulong SendOrder(ENUM_ORDER_TYPE orderType, double volume, double price,
                double sl, double tp, string comment)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_PENDING;
   request.symbol = _Symbol;
   request.volume = volume;
   request.type = orderType;
   request.price = price;
   request.sl = sl;
   request.tp = tp;
   request.deviation = Slippage;
   request.comment = comment;
   request.magic = InpMagic;
   request.type_filling = ORDER_FILLING_RETURN;
   request.type_time = ORDER_TIME_GTC;

   if (OrderSend(request, result))
   {
      return result.order;
   }
   else
   {
      Print("OrderSend failed: ", result.retcode);
      return 0;
   }
}

//+------------------------------------------------------------------+
//| Modify order                                                     |
//+------------------------------------------------------------------+
bool ModifyOrder(ulong ticket, double price, double sl, double tp)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_MODIFY;
   request.order = ticket;
   request.price = price;
   request.sl = sl;
   request.tp = tp;

   return OrderSend(request, result);
}

//+------------------------------------------------------------------+
//| Modify position                                                   |
//+------------------------------------------------------------------+
bool ModifyPosition(ulong ticket, double sl, double tp)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_SLTP;
   request.position = ticket;
   request.sl = sl;
   request.tp = tp;
   request.magic = InpMagic;
   request.symbol = _Symbol;

   return OrderSend(request, result);
}

//+------------------------------------------------------------------+
//| Delete order                                                     |
//+------------------------------------------------------------------+
bool OrderDelete(ulong ticket)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_REMOVE;
   request.order = ticket;

   return OrderSend(request, result);
}

//+------------------------------------------------------------------+
//| Calculate trailing stop distance                                 |
//+------------------------------------------------------------------+
double CalculateTrailingStop(double priceMove, double minDist, double activeDist,
                             double baseDist, double maxDist)
{
   if (maxDist == 0)
      return MathMax(activeDist, minDist);
   double ratio = priceMove / maxDist;
   double dynamicDist = (activeDist - baseDist) * ratio + baseDist;
   return MathMax(MathMax(dynamicDist, activeDist), minDist);
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk management                      |
//+------------------------------------------------------------------+
double CalcLots(double slPoints)
{
   double lots = MinLotSize;
   double AccountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double EquityBalance = AccountInfoDouble(ACCOUNT_EQUITY);
   double FreeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double risk = 0;
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);

   switch (LotType)
   {
   case Fixed_Lots:
      lots = FixedLot;
      break;

   case Pct_of_Balance:
      risk = AccountBalance * RiskPercent / 100;
      lots = risk / (slPoints * tickValue / tickSize);
      break;

   case Pct_of_Equity:
      risk = EquityBalance * RiskPercent / 100;
      lots = risk / (slPoints * tickValue / tickSize);
      break;

   case Pct_of_Free_Margin:
      risk = FreeMargin * RiskPercent / 100;
      lots = risk / (slPoints * tickValue / tickSize);
      break;
   }

   // Ensure lot size is within limits
   lots = MathMax(MinLotSize, MathMin(MaxLotSize, lots));

   // Round to lot step
   if (LotStepSize > 0)
   {
      lots = MathRound(lots / LotStepSize) * LotStepSize;
   }

   return lots;
}
//+------------------------------------------------------------------+