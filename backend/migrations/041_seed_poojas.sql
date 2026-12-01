-- Starter pooja catalog (same poojas the website listed statically). Images are left empty:
-- upload real pictures in Admin → Pooja → Pooja catalog. Only runs on an empty table.
INSERT INTO poojas (name, slug, short_description, description, benefits, includes, price, duration, sort_order)
SELECT * FROM (VALUES
  ('Graha Shanti Puja', 'graha-shanti-puja', 'A ritual to pacify malefic planetary influences and restore balance in your chart.', 'Graha Shanti Puja is performed to calm the negative effects of unfavourable planetary positions in your birth chart. Our experienced pandits perform the complete Vedic ritual with proper mantras and offerings to help bring peace, stability and balance back into your life.', 'Eases the effect of malefic planets (Shani, Rahu, Ketu and others)
Brings mental peace and emotional stability
Supports smoother progress in career and relationships
Reduces recurring obstacles linked to planetary doshas', 'Live video of the ritual
Sankalp in your name and gotra
Prasad delivery
Post-puja guidance call', 2100, 'Approx 2 hours', 1),
  ('Navgraha Puja', 'navgraha-puja', 'Worship of all nine planetary deities for overall harmony and protection.', 'Navgraha Puja honours all nine celestial bodies of Vedic astrology together — Surya, Chandra, Mangal, Budh, Guru, Shukra, Shani, Rahu and Ketu. It is traditionally performed to bring overall harmony, protection from misfortune and support for important life decisions.', 'Balances the influence of all nine planets together
Traditionally performed before major life events
Believed to reduce obstacles across career, health and relationships
Strengthens favourable planetary periods (dashas)', 'Live video of the ritual
Navgraha samagri and offerings
Prasad delivery
Puja completion certificate', 2800, 'Approx 2.5 hours', 2),
  ('Ganesh Puja', 'ganesh-puja', 'Invoke Lord Ganesha to remove obstacles before starting something new.', 'Ganesh Puja is performed to seek the blessings of Lord Ganesha, the remover of obstacles, before starting a new venture, home, business or important milestone. The ritual includes traditional mantras, aarti and offerings performed by a qualified pandit.', 'Removes obstacles before new beginnings
Brings good fortune to new homes, offices and ventures
Ideal before weddings, griha pravesh or business launches
Simple, auspicious ritual suitable for any occasion', 'Live video of the ritual
Modak and prasad delivery
Sankalp in your name and gotra', 1500, 'Approx 1.5 hours', 3),
  ('Lakshmi Puja', 'lakshmi-puja', 'Invite prosperity and abundance into your home or business.', 'Lakshmi Puja invokes Goddess Lakshmi, the deity of wealth and prosperity. It is commonly performed during Diwali, on moving into a new home, or at the start of a new financial year to invite abundance and remove financial stagnation.', 'Invites prosperity and financial growth
Popular during Diwali and new business launches
Believed to remove obstacles to wealth accumulation
Brings positive energy into homes and workplaces', 'Live video of the ritual
Prasad delivery
Sankalp in your name and gotra', 1800, 'Approx 1.5 hours', 4),
  ('Satyanarayan Puja', 'satyanarayan-puja', 'A traditional puja of gratitude performed for wellbeing and fulfilment of wishes.', 'Satyanarayan Puja is a widely performed ritual of gratitude to Lord Vishnu, often done to mark a happy occasion, fulfilment of a wish, or simply to bring wellbeing to the family. It includes the traditional katha (story) recitation and prasad distribution.', 'Expresses gratitude and invites continued blessings
Commonly performed after achieving a personal milestone
Strengthens family harmony and wellbeing
Includes traditional katha recitation', 'Live video of the ritual
Katha recitation
Prasad delivery', 2200, 'Approx 2 hours', 5),
  ('Rudra Abhishek', 'rudra-abhishek', 'A powerful Shiva abhishek ritual for protection and inner strength.', 'Rudra Abhishek is performed to invoke Lord Shiva in his Rudra form, offering a sacred bath (abhishek) with milk, honey, water and other traditional items while chanting Rudra mantras. It is sought for protection, courage and removal of deep-seated fears.', 'Believed to offer strong protective energy
Helps build inner strength and courage
Traditionally performed during Shravan month or on Mondays
Supports recovery from prolonged difficulties', 'Live video of the ritual
Panchamrit abhishek samagri
Prasad delivery', 2500, 'Approx 2 hours', 6),
  ('Durga Puja', 'durga-puja', 'Seek the blessings of Goddess Durga for strength and protection from negativity.', 'Durga Puja invokes the protective and powerful energy of Goddess Durga. This ritual is often performed during Navratri or whenever extra strength and protection from negative influences is sought, whether for a person, a family or a new venture.', 'Invokes protective and courageous energy
Popular during Navratri and festive occasions
Believed to ward off negative influences
Brings confidence during challenging periods', 'Live video of the ritual
Prasad delivery
Sankalp in your name and gotra', 2400, 'Approx 2 hours', 7),
  ('Griha Pravesh Puja', 'griha-pravesh-puja', 'The traditional housewarming ritual for a new home, performed the auspicious way.', 'Griha Pravesh Puja marks the auspicious entry into a new home. Our pandits guide you through the complete ritual, including Vastu-aligned offerings and mantras, to help ensure the new home starts on a positive and harmonious note.', 'Traditional, auspicious start to life in a new home
Vastu-aligned rituals and directional offerings
Believed to bring peace and prosperity to the household
Includes guidance on auspicious entry timing (muhurat)', 'Live video of the ritual
Muhurat guidance
Prasad delivery
Post-puja guidance call', 3200, 'Approx 2.5 hours', 8)
) AS v(name, slug, short_description, description, benefits, includes, price, duration, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM poojas);
