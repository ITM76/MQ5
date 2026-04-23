// Population.mqh
#ifndef POPULATION_MQH
#define POPULATION_MQH

#include "NEAT.mqh"

class CPopulation : public CObject
{
 private:
   CArrayObj m_species;
   CArrayObj m_genomes;
   int m_generation;
   double m_max_fitness;
   Genome *m_best_genome;

 public:
   CPopulation()
   {
      m_generation = 0;
      m_max_fitness = 0;
      m_best_genome = NULL;
   }

   ~CPopulation()
   {
      for (int i = 0; i < m_genomes.Total(); i++)
      {
         Genome *genome = (Genome *)m_genomes.At(i);
         delete genome;
      }
      m_genomes.Clear();

      for (int i = 0; i < m_species.Total(); i++)
      {
         Species *species = (Species *)m_species.At(i);
         delete species;
      }
      m_species.Clear();
   }

   void Initialize(int pop_size, int inputs, int outputs)
   {
      m_genomes.Clear();

      for (int i = 0; i < pop_size; i++)
      {
         Genome *genome = new Genome();
         genome.InitializeMinimal(inputs, outputs);
         m_genomes.Add(genome);
      }

      m_generation = 0;
      m_max_fitness = 0;
      m_best_genome = NULL;
   }

   void Speciate()
   {
      // Clear existing species genomes
      for (int i = 0; i < m_species.Total(); i++)
      {
         Species *species = (Species *)m_species.At(i);
         species.genomes.Clear();
      }

      // Assign genomes to species
      for (int i = 0; i < m_genomes.Total(); i++)
      {
         Genome *genome = (Genome *)m_genomes.At(i);
         bool found_species = false;

         for (int j = 0; j < m_species.Total(); j++)
         {
            Species *species = (Species *)m_species.At(j);

            if (species.genomes.Total() == 0)
            {
               species.genomes.Add(genome);
               found_species = true;
               break;
            }
            else
            {
               // Calculate compatibility with first genome in species
               Genome *rep = (Genome *)species.genomes.At(0);
               double distance = genome.CalculateDistance(rep);

               if (distance < 3.0)
               { // Compatibility threshold
                  species.genomes.Add(genome);
                  found_species = true;
                  break;
               }
            }
         }

         if (!found_species)
         {
            Species *new_species = new Species();
            new_species.genomes.Add(genome);
            m_species.Add(new_species);
         }
      }

      // Remove empty species
      for (int i = m_species.Total() - 1; i >= 0; i--)
      {
         Species *species = (Species *)m_species.At(i);
         if (species.genomes.Total() == 0)
         {
            delete m_species.Detach(i);
         }
      }
   }

   void CalculateFitness()
   {
      double total_fitness = 0;
      m_max_fitness = 0;
      m_best_genome = NULL;

      for (int i = 0; i < m_genomes.Total(); i++)
      {
         Genome *genome = (Genome *)m_genomes.At(i);
         double fitness = genome.GetFitness();

         if (fitness > m_max_fitness)
         {
            m_max_fitness = fitness;
            m_best_genome = genome;
         }

         total_fitness += fitness;
      }

      // Calculate adjusted fitness for species
      for (int i = 0; i < m_species.Total(); i++)
      {
         Species *species = (Species *)m_species.At(i);
         species.average_fitness = 0;

         for (int j = 0; j < species.genomes.Total(); j++)
         {
            Genome *genome = (Genome *)species.genomes.At(j);
            species.average_fitness += genome.GetFitness();
         }

         if (species.genomes.Total() > 0)
         {
            species.average_fitness /= species.genomes.Total();
         }
      }
   }

   void Evolve()
   {
      m_generation++;

      Speciate();
      CalculateFitness();

      // Create new generation
      CArrayObj new_genomes;

      // Keep best genome
      if (m_best_genome != NULL)
      {
         new_genomes.Add(m_best_genome);
      }

      // Breed new genomes from each species
      double total_average_fitness = 0;
      for (int i = 0; i < m_species.Total(); i++)
      {
         Species *species = (Species *)m_species.At(i);
         total_average_fitness += species.average_fitness;
      }

      if (total_average_fitness <= 0)
         total_average_fitness = 1;

      int total_offspring = 0;
      for (int i = 0; i < m_species.Total(); i++)
      {
         Species *species = (Species *)m_species.At(i);

         // Calculate how many offspring this species gets
         double breed_count = (species.average_fitness / total_average_fitness) * (POPULATION_SIZE - 1);
         int offspring_count = (int)MathRound(breed_count);

         for (int j = 0; j < offspring_count; j++)
         {
            Genome *child = species.BreedChild();
            if (child != NULL)
            {
               species.MutateChild(child);
               new_genomes.Add(child);
               total_offspring++;
            }
         }
      }

      // Fill remaining slots with random genomes
      while (new_genomes.Total() < POPULATION_SIZE && m_species.Total() > 0)
      {
         int species_idx = MathRand() % m_species.Total();
         Species *species = (Species *)m_species.At(species_idx);

         Genome *child = species.BreedChild();
         if (child != NULL)
         {
            species.MutateChild(child);
            new_genomes.Add(child);
            total_offspring++;
         }
      }

      // Clean up old genomes (except best one which we kept)
      for (int i = 0; i < m_genomes.Total(); i++)
      {
         Genome *genome = (Genome *)m_genomes.At(i);
         if (genome != m_best_genome)
         {
            delete genome;
         }
      }

      // Replace old generation
      m_genomes.Clear();
      for (int i = 0; i < new_genomes.Total(); i++)
      {
         m_genomes.Add(new_genomes.At(i));
      }
   }

   Genome *GetBestGenome()
   {
      return m_best_genome;
   }
   double GetBestFitness()
   {
      return m_max_fitness;
   }
   int GetGeneration()
   {
      return m_generation;
   }

   CArrayObj *GetGenomes()
   {
      return &m_genomes;
   }
   int GetPopulationSize()
   {
      return m_genomes.Total();
   }
};

#endif