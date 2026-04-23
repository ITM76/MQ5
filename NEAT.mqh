// NEAT.mqh
#ifndef NEAT_MQH
#define NEAT_MQH

#include <Arrays\ArrayObj.mqh>
#include <Arrays\List.mqh>
#include <Math\Stat\Normal.mqh>
#include <Object.mqh>
#include <Trade\Trade.mqh>

// Constants
#define MAX_NODES 256
#define INPUT_SIZE 20
#define OUTPUT_SIZE 3
#define POPULATION_SIZE 100
#define GENERATIONS 50

// Node types
enum NodeType
{
   NODE_INPUT,
   NODE_HIDDEN,
   NODE_OUTPUT,
   NODE_BIAS
};

// Forward declaration
class Genome;
class Species;

// Connection gene
class ConnectionGene : public CObject
{
 public:
   int innovation;
   int from;
   int to;
   double weight;
   bool enabled;

   ConnectionGene()
   {
      innovation = 0;
      from = 0;
      to = 0;
      weight = 0;
      enabled = true;
   }

   ConnectionGene(int f, int t, double w, bool e, int inno)
   {
      from = f;
      to = t;
      weight = w;
      enabled = e;
      innovation = inno;
   }

   ConnectionGene *Copy()
   {
      return new ConnectionGene(from, to, weight, enabled, innovation);
   }
};

// Node gene
class NodeGene : public CObject
{
 public:
   int id;
   NodeType type;
   double value;
   double bias;

   NodeGene()
   {
      id = 0;
      type = NODE_INPUT;
      value = 0;
      bias = 0;
   }

   NodeGene(int i, NodeType t)
   {
      id = i;
      type = t;
      value = 0;
      bias = 0;
   }

   NodeGene *Copy()
   {
      NodeGene *node = new NodeGene(id, type);
      node.value = value;
      node.bias = bias;
      return node;
   }
};

// Global innovation counter
int GlobalInnovationCounter = 1000;

// Genome class
class Genome : public CObject
{
 private:
   CArrayObj m_connections;
   CArrayObj m_nodes;
   double m_fitness;
   double m_adjusted_fitness;
   int m_max_neuron;
   int m_global_rank;

   // Private helper methods
   NodeGene *GetNodeById(int id)
   {
      for (int i = 0; i < m_nodes.Total(); i++)
      {
         NodeGene *node = (NodeGene *)m_nodes.At(i);
         if (node.id == id)
            return node;
      }
      return NULL;
   }

   bool ConnectionExists(int from, int to)
   {
      for (int i = 0; i < m_connections.Total(); i++)
      {
         ConnectionGene *conn = (ConnectionGene *)m_connections.At(i);
         if (conn.from == from && conn.to == to)
            return true;
      }
      return false;
   }

   bool CheckPath(int start, int target, bool &visited[])
   {
      if (start == target)
         return true;
      if (visited[start])
         return false;

      visited[start] = true;

      for (int i = 0; i < m_connections.Total(); i++)
      {
         ConnectionGene *conn = (ConnectionGene *)m_connections.At(i);
         if (conn.enabled && conn.from == start)
         {
            if (CheckPath(conn.to, target, visited))
            {
               return true;
            }
         }
      }

      return false;
   }

 public:
   Genome()
   {
      m_fitness = 0;
      m_adjusted_fitness = 0;
      m_max_neuron = 0;
      m_global_rank = 0;
   }

   ~Genome()
   {
      m_connections.FreeMode(true);
      m_nodes.FreeMode(true);
      m_connections.Shutdown();
      m_nodes.Shutdown();
   }

   // Public methods
   void InitializeMinimal(int inputs, int outputs)
   {
      // Create input nodes (including bias)
      for (int i = 0; i < inputs; i++)
      {
         AddNodeGene(new NodeGene(i, NODE_INPUT));
      }
      AddNodeGene(new NodeGene(inputs, NODE_BIAS));

      // Create output nodes
      for (int i = 0; i < outputs; i++)
      {
         AddNodeGene(new NodeGene(inputs + 1 + i, NODE_OUTPUT));
      }

      m_max_neuron = inputs + outputs + 1;

      // Fully connect inputs to outputs
      for (int i = 0; i <= inputs; i++)
      { // Include bias
         for (int j = 0; j < outputs; j++)
         {
            int from = i;
            int to = inputs + 1 + j;
            int error_code = 0;
            double weight = MathRandomNormal(0, 1, error_code);
            if (error_code != 0)
               weight = MathRand() / 32767.0 * 2 - 1;

            AddConnectionGene(new ConnectionGene(from, to, weight, true, GlobalInnovationCounter++));
         }
      }
   }

   void AddNodeGene(NodeGene *node)
   {
      m_nodes.Add(node);
      m_max_neuron = MathMax(m_max_neuron, node.id);
   }

   void AddConnectionGene(ConnectionGene *conn)
   {
      m_connections.Add(conn);
   }

   // Activation functions
   double Sigmoid(double x)
   {
      return 1.0 / (1.0 + MathExp(-4.9 * x));
   }

   double Tanh(double x)
   {
      return MathTanh(x);
   }

   double ReLU(double x)
   {
      return MathMax(0, x);
   }

   // Feed forward - returns array of outputs
   void Evaluate(double &inputs[], double &outputs[])
   {
      ArrayResize(outputs, OUTPUT_SIZE);
      ArrayInitialize(outputs, 0);

      // Reset node values
      for (int i = 0; i < m_nodes.Total(); i++)
      {
         NodeGene *node = (NodeGene *)m_nodes.At(i);
         node.value = 0;
         if (node.type == NODE_BIAS)
         {
            node.value = 1.0;
         }
      }

      // Set input values
      int input_idx = 0;
      for (int i = 0; i < m_nodes.Total(); i++)
      {
         NodeGene *node = (NodeGene *)m_nodes.At(i);
         if (node.type == NODE_INPUT && input_idx < ArraySize(inputs))
         {
            node.value = inputs[input_idx++];
         }
      }

      // Forward pass
      bool updated = true;
      int max_iter = 100;

      while (updated && max_iter-- > 0)
      {
         updated = false;

         for (int i = 0; i < m_connections.Total(); i++)
         {
            ConnectionGene *conn = (ConnectionGene *)m_connections.At(i);
            if (!conn.enabled)
               continue;

            NodeGene *from_node = GetNodeById(conn.from);
            NodeGene *to_node = GetNodeById(conn.to);

            if (from_node == NULL || to_node == NULL)
               continue;

            double contribution = from_node.value * conn.weight;

            // Special case for bias
            if (from_node.type == NODE_BIAS)
            {
               to_node.value += conn.weight; // Bias connection
            }
            else
            {
               to_node.value += contribution;
            }

            updated = true;
         }

         // Apply activation to hidden and output nodes
         for (int i = 0; i < m_nodes.Total(); i++)
         {
            NodeGene *node = (NodeGene *)m_nodes.At(i);
            if (node.type == NODE_HIDDEN || node.type == NODE_OUTPUT)
            {
               node.value = Tanh(node.value);
            }
         }
      }

      // Get outputs
      int output_idx = 0;
      for (int i = 0; i < m_nodes.Total(); i++)
      {
         NodeGene *node = (NodeGene *)m_nodes.At(i);
         if (node.type == NODE_OUTPUT && output_idx < OUTPUT_SIZE)
         {
            outputs[output_idx++] = node.value;
         }
      }
   }

   // Mutation functions
   void MutateWeights(double rate = 0.8)
   {
      for (int i = 0; i < m_connections.Total(); i++)
      {
         ConnectionGene *conn = (ConnectionGene *)m_connections.At(i);
         if (MathRand() / 32767.0 < rate)
         {
            double r = MathRand() / 32767.0;
            if (r < 0.1)
            {
               int error_code = 0;
               conn.weight = MathRandomNormal(0, 1, error_code);
               if (error_code != 0)
                  conn.weight = MathRand() / 32767.0 * 2 - 1;
            }
            else
            {
               int error_code = 0;
               conn.weight += MathRandomNormal(0, 0.1, error_code);
               conn.weight = MathMin(MathMax(conn.weight, -3), 3);
            }
         }
      }
   }

   void AddConnection()
   {
      if (m_nodes.Total() < 2)
         return;

      int from_idx, to_idx;
      NodeGene *from_node, *to_node;
      int attempts = 100;

      while (attempts-- > 0)
      {
         from_idx = MathRand() % m_nodes.Total();
         to_idx = MathRand() % m_nodes.Total();

         from_node = (NodeGene *)m_nodes.At(from_idx);
         to_node = (NodeGene *)m_nodes.At(to_idx);

         // Check if valid connection
         if (from_node.id == to_node.id)
            continue;
         if (from_node.type == NODE_OUTPUT)
            continue;
         if (to_node.type == NODE_INPUT || to_node.type == NODE_BIAS)
            continue;
         if (ConnectionExists(from_node.id, to_node.id))
            continue;

         // Check for cycles
         bool visited[];
         ArrayResize(visited, m_max_neuron + 10);
         ArrayInitialize(visited, false);
         if (CheckPath(to_node.id, from_node.id, visited))
            continue;

         break;
      }

      if (attempts <= 0)
         return;

      int error_code = 0;
      double weight = MathRandomNormal(0, 1, error_code);
      if (error_code != 0)
         weight = MathRand() / 32767.0 * 2 - 1;

      ConnectionGene *conn = new ConnectionGene(from_node.id, to_node.id, weight, true, GlobalInnovationCounter++);
      m_connections.Add(conn);
   }

   void AddNode()
   {
      if (m_connections.Total() == 0)
         return;

      // Pick a random connection to split
      int conn_idx = MathRand() % m_connections.Total();
      ConnectionGene *conn = (ConnectionGene *)m_connections.At(conn_idx);
      if (!conn.enabled)
         return;

      // Disable old connection
      conn.enabled = false;

      // Create new node
      int new_node_id = ++m_max_neuron;
      NodeGene *new_node = new NodeGene(new_node_id, NODE_HIDDEN);
      m_nodes.Add(new_node);

      // Create two new connections
      double weight1 = 1.0;
      double weight2 = conn.weight;

      ConnectionGene *conn1 = new ConnectionGene(conn.from, new_node_id, weight1, true, GlobalInnovationCounter++);
      ConnectionGene *conn2 = new ConnectionGene(new_node_id, conn.to, weight2, true, GlobalInnovationCounter++);

      m_connections.Add(conn1);
      m_connections.Add(conn2);
   }

   // Genetic operations
   static Genome *Crossover(Genome *parent1, Genome *parent2)
   {
      if (parent1 == NULL || parent2 == NULL)
         return NULL;

      Genome *child = new Genome();

      // Inherit nodes from fitter parent
      Genome *fitter = (parent1.m_fitness > parent2.m_fitness) ? parent1 : parent2;

      for (int i = 0; i < fitter.m_nodes.Total(); i++)
      {
         NodeGene *node = (NodeGene *)fitter.m_nodes.At(i);
         child.AddNodeGene(node.Copy());
      }

      child.m_max_neuron = fitter.m_max_neuron;

      // Inherit connections with random weights from parents
      for (int i = 0; i < parent1.m_connections.Total(); i++)
      {
         ConnectionGene *conn1 = (ConnectionGene *)parent1.m_connections.At(i);

         // Find matching connection in parent2
         ConnectionGene *conn2 = NULL;
         for (int j = 0; j < parent2.m_connections.Total(); j++)
         {
            ConnectionGene *temp = (ConnectionGene *)parent2.m_connections.At(j);
            if (temp.from == conn1.from && temp.to == conn1.to)
            {
               conn2 = temp;
               break;
            }
         }

         if (conn2 != NULL)
         {
            // Both parents have the connection
            double weight = (MathRand() / 32767.0 < 0.5) ? conn1.weight : conn2.weight;
            bool enabled = (MathRand() / 32767.0 < 0.75) ? conn1.enabled : conn2.enabled;
            child.AddConnectionGene(new ConnectionGene(conn1.from, conn1.to, weight, enabled, conn1.innovation));
         }
         else if (parent1.m_fitness > parent2.m_fitness)
         {
            // Only fitter parent has the connection
            child.AddConnectionGene(new ConnectionGene(conn1.from, conn1.to, conn1.weight, conn1.enabled, conn1.innovation));
         }
      }

      return child;
   }

   // Fitness
   double GetFitness()
   {
      return m_fitness;
   }
   void SetFitness(double f)
   {
      m_fitness = f;
   }

   double GetAdjustedFitness()
   {
      return m_adjusted_fitness;
   }
   void SetAdjustedFitness(double f)
   {
      m_adjusted_fitness = f;
   }

   int GetGlobalRank()
   {
      return m_global_rank;
   }
   void SetGlobalRank(int r)
   {
      m_global_rank = r;
   }

   // Statistics
   int GetConnectionCount()
   {
      return m_connections.Total();
   }
   int GetNodeCount()
   {
      return m_nodes.Total();
   }

   // Calculate compatibility distance
   double CalculateDistance(Genome *other)
   {
      if (other == NULL)
         return 1000;

      int excess = MathAbs(GetConnectionCount() - other.GetConnectionCount());
      double weight_diff = 0;
      int matching = 0;

      // Calculate average weight difference of matching genes
      for (int i = 0; i < m_connections.Total(); i++)
      {
         ConnectionGene *conn1 = (ConnectionGene *)m_connections.At(i);

         for (int j = 0; j < other.m_connections.Total(); j++)
         {
            ConnectionGene *conn2 = (ConnectionGene *)other.m_connections.At(j);

            if (conn1.from == conn2.from && conn1.to == conn2.to)
            {
               weight_diff += MathAbs(conn1.weight - conn2.weight);
               matching++;
               break;
            }
         }
      }

      if (matching > 0)
      {
         weight_diff /= matching;
      }

      double N = MathMax(GetConnectionCount(), other.GetConnectionCount());
      if (N < 20)
         N = 1;

      return (excess * 1.0) + (weight_diff * 0.5);
   }

   // Save/Load
   void Save(string filename)
   {
      int handle = FileOpen(filename, FILE_WRITE | FILE_BIN);
      if (handle == INVALID_HANDLE)
         return;

      // Save nodes
      int node_count = m_nodes.Total();
      FileWriteInteger(handle, node_count);

      for (int i = 0; i < node_count; i++)
      {
         NodeGene *node = (NodeGene *)m_nodes.At(i);
         FileWriteInteger(handle, node.id);
         FileWriteInteger(handle, (int)node.type);
         FileWriteDouble(handle, node.bias);
      }

      // Save connections
      int conn_count = m_connections.Total();
      FileWriteInteger(handle, conn_count);

      for (int i = 0; i < conn_count; i++)
      {
         ConnectionGene *conn = (ConnectionGene *)m_connections.At(i);
         FileWriteInteger(handle, conn.innovation);
         FileWriteInteger(handle, conn.from);
         FileWriteInteger(handle, conn.to);
         FileWriteDouble(handle, conn.weight);
         FileWriteInteger(handle, conn.enabled ? 1 : 0);
      }

      FileClose(handle);
   }

   bool Load(string filename)
   {
      int handle = FileOpen(filename, FILE_READ | FILE_BIN);
      if (handle == INVALID_HANDLE)
         return false;

      m_nodes.Clear();
      m_connections.Clear();

      // Load nodes
      int node_count = FileReadInteger(handle);

      for (int i = 0; i < node_count; i++)
      {
         int id = FileReadInteger(handle);
         NodeType type = (NodeType)FileReadInteger(handle);
         double bias = FileReadDouble(handle);

         NodeGene *node = new NodeGene(id, type);
         node.bias = bias;
         m_nodes.Add(node);
         m_max_neuron = MathMax(m_max_neuron, id);
      }

      // Load connections
      int conn_count = FileReadInteger(handle);

      for (int i = 0; i < conn_count; i++)
      {
         int innovation = FileReadInteger(handle);
         int from = FileReadInteger(handle);
         int to = FileReadInteger(handle);
         double weight = FileReadDouble(handle);
         bool enabled = FileReadInteger(handle) == 1;

         ConnectionGene *conn = new ConnectionGene(from, to, weight, enabled, innovation);
         m_connections.Add(conn);
      }

      FileClose(handle);
      return true;
   }
};

// Species class
class Species : public CObject
{
 public:
   CArrayObj genomes;
   double top_fitness;
   double average_fitness;
   int staleness;

   Species()
   {
      top_fitness = 0;
      average_fitness = 0;
      staleness = 0;
   }

   Genome *BreedChild()
   {
      if (genomes.Total() == 0)
         return NULL;

      // If only one genome, clone it
      if (genomes.Total() == 1)
      {
         Genome *parent = (Genome *)genomes.At(0);
         Genome *child = Genome::Crossover(parent, parent);
         return child;
      }

      // Crossover between two random genomes
      int idx1 = MathRand() % genomes.Total();
      int idx2 = MathRand() % genomes.Total();

      // Ensure they're different
      while (idx2 == idx1 && genomes.Total() > 1)
      {
         idx2 = MathRand() % genomes.Total();
      }

      Genome *parent1 = (Genome *)genomes.At(idx1);
      Genome *parent2 = (Genome *)genomes.At(idx2);

      Genome *child = Genome::Crossover(parent1, parent2);

      return child;
   }

   void MutateChild(Genome *child)
   {
      if (child == NULL)
         return;

      double r = MathRand() / 32767.0;

      if (r < 0.8)
      {
         child.MutateWeights();
      }
      if (r < 0.05)
      {
         child.AddConnection();
      }
      if (r < 0.03)
      {
         child.AddNode();
      }
   }
};

#endif