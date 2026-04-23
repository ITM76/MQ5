// NEAT_Trader.mq5
#property copyright "NEAT Trader"
#property link "www.example.com"
#property version "1.00"
#property strict

#include "NEAT.mqh"
#include "Population.mqh"
#include "TickProcessor.mqh"
#include "TradingSimulator.mqh"

// Rename SymbolName to avoid conflict with built-in
input string tradingSymbolName = "EURUSD";
input int trainingDays = 5;
input int populationSize = 50;
input int generations = 30;
input double initialBalance = 10000.0;
input double riskPerTrade = 1.0;
input bool trainMode = true;
input bool useValidation = true;
input int validationDays = 1;

// Declare global variables properly
CTickProcessor tick_processor; // Added 'C' prefix to match class declaration
CPopulation population;        // Added 'C' prefix to match class declaration

// Global variables
int current_generation = 0;
int current_genome = 0;
bool training_complete = false;
Genome *best_trading_genome = NULL;

// Timer for training
datetime last_training_time = 0;
int training_interval = 60; // Process one genome per minute

// Forward declarations
void EvaluateCurrentGenome();
double SimulateTrading(Genome *genome, int start_bar, int end_bar);
void ExecuteTrading();
double CalculateLotSize();
void ProcessTraining();

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("Initializing NEAT Trader...");

   /*if (!tick_processor.LoadData(tradingSymbolName & IntegerToString(trainingDays)))
   {
      Print("Failed to load data");
      return INIT_FAILED;
   }*/

   if (trainMode)
   {
      Print("Starting NEAT training with population size: ", IntegerToString(populationSize));
      population.Initialize(populationSize, 20, 3); // 20 inputs, 3 outputs
      current_generation = 0;
      current_genome = 0;
      training_complete = false;

      // Evaluate first genome to start
      EvaluateCurrentGenome();
   }
   else
   {
      // Load pre-trained genome
      best_trading_genome = new Genome();
      if (!best_trading_genome.Load("FinalBestGenome.neat"))
      {
         Print("Failed to load trained genome. Switching to training mode.");
         trainMode = true;
         population.Initialize(populationSize, 20, 3);
      }
      else
      {
         Print("Successfully loaded trained genome");
      }
   }

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if (trainMode && !training_complete)
   {
      // Training mode - process one genome per tick
      ProcessTraining();
   }
   else if (!trainMode && best_trading_genome != NULL)
   {
      // Trading mode
      ExecuteTrading();
   }
}

//+------------------------------------------------------------------+
//| Training processing                                              |
//+------------------------------------------------------------------+
void ProcessTraining()
{
   if (current_generation >= Generations)
   {
      Print("Training complete! Best fitness: ", DoubleToString(population.GetBestFitness(), 2));

      // Save best genome
      best_trading_genome = population.GetBestGenome();
      if (best_trading_genome != NULL)
      {
         best_trading_genome.Save("FinalBestGenome.neat");
         Print("Saved best genome to FinalBestGenome.neat");
      }

      training_complete = true;
      return;
   }

   // Evaluate current genome
   if (current_genome < populationSize)
   {
      EvaluateCurrentGenome();
      current_genome++;
   }
   else
   {
      // Move to next generation
      PrintFormat("Generation %d complete. Best fitness: %.2f",
                  current_generation,
                  population.GetBestFitness());

      population.Evolve();
      current_generation++;
      current_genome = 0;

      // Save best genome every 5 generations
      if (current_generation % 5 == 0 && population.GetBestGenome() != NULL)
      {
         string filename = "BestGenome_Gen" + IntegerToString(current_generation) + ".neat";
         population.GetBestGenome().Save(filename);
         Print("Saved intermediate genome: ", filename);
      }
   }
}

//+------------------------------------------------------------------+
//| Evaluate current genome                                          |
//+------------------------------------------------------------------+
void EvaluateCurrentGenome()
{
   if (current_genome >= populationSize)
      return;

   CArrayObj *genomes = population.GetGenomes();
   if (genomes == NULL || genomes.Total() <= current_genome)
      return;

   Genome *genome = (Genome *)genomes.At(current_genome);
   if (genome == NULL)
      return;

   // Use first trainingDays for training, rest for validation if enabled
   int training_bars = trainingDays * 24 * 60; // 1-minute bars

   // Simulate trading with this genome
   double fitness = SimulateTrading(genome, 0, training_bars);
   genome.SetFitness(fitness);

   PrintFormat("Gen %d, Genome %d: Fitness = %.2f",
               current_generation, current_genome, fitness);
}

//+------------------------------------------------------------------+
//| Simulate trading with a genome                                   |
//+------------------------------------------------------------------+
double SimulateTrading(Genome *genome, int start_bar, int end_bar)
{
   if (genome == NULL)
      return 0;

   CTradingSimulator simulator(InitialBalance);
   simulator.SetPositionSize(simulator.CalculateOptimalPositionSize(riskPerTrade, 100));

   // Get rates data
   MqlRates rates[];
   int total_bars = tick_processor.GetRatesCount(); // We need to add this method

   if (total_bars <= 0)
      return 0;

   // Loop through bars
   for (int i = start_bar + 100; i < MathMin(end_bar, total_bars) - 1; i++)
   {
      // Extract features
      tick_processor.ExtractFeatures(i);
      double features[20];
      tick_processor.GetFeatures(features);

      // Get network output
      double outputs[3];
      genome.Evaluate(features, outputs);

      // Interpret outputs: [0]=Buy, [1]=Sell, [2]=Close
      double buy_signal = outputs[0];
      double sell_signal = outputs[1];
      double close_signal = outputs[2];

      // Get current price - we need to access the rates data
      // We'll need to modify TickProcessor to provide this
      double current_price = 0;

      // For now, use a placeholder - you'll need to implement this properly
      current_price = 1.0; // Placeholder

      simulator.UpdateEquity(current_price);

      // Trading logic
      if (simulator.HasPosition())
      {
         // Check if we should close
         if (close_signal > 0.7)
         {
            simulator.ClosePosition(current_price);
         }
      }
      else
      {
         // Check if we should open a position
         if (buy_signal > 0.7 && buy_signal > sell_signal)
         {
            simulator.OpenLong(current_price, simulator.GetPositionSize());
         }
         else if (sell_signal > 0.7 && sell_signal > buy_signal)
         {
            simulator.OpenShort(current_price, simulator.GetPositionSize());
         }
      }
   }

   return simulator.CalculateFitness();
}

//+------------------------------------------------------------------+
//| Execute live trading                                             |
//+------------------------------------------------------------------+
void ExecuteTrading()
{
   if (best_trading_genome == NULL)
      return;

   // Check if we have a position
   if (PositionSelect(tradingSymbolName))
   {
      // We have an open position, check if we should close
      double current_price = SymbolInfoDouble(tradingSymbolName, SYMBOL_BID);

      // Extract features from recent data
      MqlRates rates[];
      int copied = CopyRates(tradingSymbolName, PERIOD_M1, 0, 100, rates);
      if (copied > 0)
      {
         tick_processor.ExtractFeatures(copied - 1);
         double features[20];
         tick_processor.GetFeatures(features);

         double outputs[3];
         best_trading_genome.Evaluate(features, outputs);

         // Check close signal
         if (outputs[2] > 0.7)
         {
            CTrade trade;
            trade.PositionClose(tradingSymbolName);
            Print("Position closed based on NEAT signal");
         }
      }
   }
   else
   {
      // No position, check if we should open one
      MqlRates rates[];
      int copied = CopyRates(tradingSymbolName, PERIOD_M1, 0, 100, rates);
      if (copied > 0)
      {
         tick_processor.ExtractFeatures(copied - 1);
         double features[20];
         tick_processor.GetFeatures(features);

         double outputs[3];
         best_trading_genome.Evaluate(features, outputs);

         double buy_signal = outputs[0];
         double sell_signal = outputs[1];
         double current_price = SymbolInfoDouble(tradingSymbolName, SYMBOL_BID);

         CTrade trade;
         double lot_size = CalculateLotSize();

         if (buy_signal > 0.7 && buy_signal > sell_signal)
         {
            double sl = current_price - 100 * _Point;
            double tp = current_price + 200 * _Point;
            trade.Buy(lot_size, tradingSymbolName, current_price, sl, tp);
            Print("Buy order placed based on NEAT signal");
         }
         else if (sell_signal > 0.7 && sell_signal > buy_signal)
         {
            double sl = current_price + 100 * _Point;
            double tp = current_price - 200 * _Point;
            trade.Sell(lot_size, tradingSymbolName, current_price, sl, tp);
            Print("Sell order placed based on NEAT signal");
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                                 |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   double account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double risk_amount = account_balance * (riskPerTrade / 100.0);
   double tick_value = SymbolInfoDouble(tradingSymbolName, SYMBOL_TRADE_TICK_VALUE_LOT);

   // For forex, tick_value is usually in account currency per lot
   if (tick_value > 0)
   {
      return risk_amount / (100 * _Point * tick_value);
   }

   // Fallback
   return 0.1;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up
   if (best_trading_genome != NULL)
   {
      delete best_trading_genome;
   }

   Print("NEAT Trader deinitialized");
}

//+------------------------------------------------------------------+
//| Timer function (optional, for periodic tasks)                    |
//+------------------------------------------------------------------+
void OnTimer()
{
   // Can be used for periodic tasks if needed
}