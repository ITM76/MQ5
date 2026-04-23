#include <Trade/Trade.mqh>

CTrade trade;
double Lots=1.0;

int ma8;
int totalBars;
ulong buyPos,sellPos;
double buyStartPosition,buySLPosition;
double sellStartPosition,sellSLPosition;
int account,equity;

int OnInit(){
   buyPos = 0;
   sellPos = 0;
   account = 0;
   equity = 0;
   ma8 = iMA(_Symbol,PERIOD_CURRENT,10,0,MODE_SMA,PRICE_CLOSE); 
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason){

}

void OnTick(){
   double currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);
   double fastMA8[];
   CopyBuffer(ma8,MAIN_LINE,1,5,fastMA8);
   double close0 = iClose(_Symbol,PERIOD_CURRENT,1);
   double open0 = iOpen(_Symbol,PERIOD_CURRENT,1);
   double ask = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   
   if(currentSpreadPoints < 5){
      if(buyPos == 0 && sellPos == 0){
         Print("1");
         executeBuy();
         executeSell();
      }
   }
   if(buyPos > 0 && sellPos > 0){
      if(ask > buyStartPosition){
         int candle=0;
         for(int i=1;i<5;i+=1){
            if(iClose(_Symbol,PERIOD_CURRENT,i)<iOpen(_Symbol,PERIOD_CURRENT,i)){
               candle = i;
               break;
            }
         }
         if(candle > 0){
         double hc = iHighest(_Symbol,PERIOD_CURRENT,MODE_CLOSE,10,candle);
         double h = iClose(_Symbol,PERIOD_CURRENT,hc);
         if((h+(20*_Point)) < ask){
            equity = equity + (sellStartPosition - bid)*100000;
            Print("5");
            processClose(sellPos);
         }
         }
      }
      if(bid < sellStartPosition){
         int candle=0;
         for(int i=1;i<5;i+=1){
            if(iClose(_Symbol,PERIOD_CURRENT,i)>iOpen(_Symbol,PERIOD_CURRENT,i)){
               candle = i;
               break;
            }
         }
         if(candle > 0){
            double lc = iLowest(_Symbol,PERIOD_CURRENT,MODE_CLOSE,10,candle);
            double l = iClose(_Symbol,PERIOD_CURRENT,lc);
            if((l-(20*_Point)) > bid){
               equity = equity + (ask - buyStartPosition)*100000;
               Print("4");
               processClose(buyPos);
            }
         }
      }
   }
   
   
   double state = equity;
   if(buyPos > 0){
      state = state + (ask - buyStartPosition)*100000;
   }
   if(sellPos > 0){
      state = state + (sellStartPosition - bid)*100000;
   }
   if(state > 20){
      account += state;
      equity=0;
      if(buyPos > 0){
         Print("2");
         processClose(buyPos);
      }
      if(sellPos > 0){
         Print("3");
         processClose(sellPos);
      }
      
   }
   
   Comment("Spread:", IntegerToString(currentSpreadPoints),"\n",
         "Account:", IntegerToString(account),"\n",
         "Equity:", IntegerToString(equity),"\n",
         "State:",IntegerToString(state),"\n",
         "Buy:",IntegerToString(buyPos),"\n");
}

void processClose(ulong &position){

   if(position <= 0) return;
   if(OrderSelect(position)) return;
   
   CPositionInfo pos;
   if(!pos.SelectByTicket(position)){
      position = 0;
      return;
   }else{
      trade.PositionClose(pos.Ticket());
      position = 0;
   }
}

void executeBuy(){

   double spred = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);
   equity = equity - (spred + 6);
   double entry = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   entry = NormalizeDouble(entry,_Digits);
   
   trade.Buy(Lots,_Symbol,entry,0,0);
   buyStartPosition = entry;
   double sl = entry-(20*_Point);
   buySLPosition = NormalizeDouble(sl,_Digits);
   buyPos = trade.ResultOrder();
}

void executeSell(){

   double spred = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);
   equity = equity - (spred + 6);
   double entry = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   entry = NormalizeDouble(entry,_Digits);
   
   trade.Sell(Lots,_Symbol,entry,0,0);
   sellStartPosition = entry;
   double sl = entry+(6*_Point)+(20*_Point);
   sellSLPosition = NormalizeDouble(sl,_Digits);
   sellPos = trade.ResultOrder();
}

bool IsNewBar(){
   int bars = iBars(_Symbol,PERIOD_CURRENT);
   if (totalBars != bars){
      totalBars = bars;
      return true;
   }
   return false;
}